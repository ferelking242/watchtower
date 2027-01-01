import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_job.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_report.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_subpage_scaffold.dart';
import 'package:watchtower/modules/widgets/custom_extended_image_provider.dart';
import 'package:watchtower/services/restore_notification_service.dart';
import 'package:watchtower/widgets/centered_toast.dart';

/// Full-page face of a running restore.
///
/// The import is a long job — tens of thousands of chapters, dozens of
/// extensions — so it owns a page instead of a modal: the system notification
/// mirrors the same state, and the dock keeps progress, extensions, log and the
/// final report one tap apart.
///
/// Visual rules: one accent (the theme primary) plus the error role, neutral
/// surfaces everywhere else. State is carried by text and iconography, not by a
/// different hue per card.
class RestoreProgressScreen extends ConsumerStatefulWidget {
  const RestoreProgressScreen({super.key});

  @override
  ConsumerState<RestoreProgressScreen> createState() =>
      _RestoreProgressScreenState();
}

class _RestoreProgressScreenState extends ConsumerState<RestoreProgressScreen> {
  bool _installing = false;
  final Set<String> _expanded = {};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(restoreProgressProvider);

    return PopScope(
      // The repair pass is what turns placeholder covers into real ones; the
      // page stays until it is over so the result cannot be missed.
      canPop: !state.isRunning,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        showCenteredToast(
          context,
          l10n.restore_background_hint,
          icon: Icons.cloud_sync_rounded,
        );
      },
      child: SettingsSubpageScaffold(
        title: l10n.restore_screen_title,
        // A task page: the title sits on the page, the back chevron on the
        // left, and there is nothing to search through.
        showSearch: false,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: state.isRunning
              ? () => showCenteredToast(
                  context,
                  l10n.restore_background_hint,
                  icon: Icons.cloud_sync_rounded,
                )
              : () => context.pop(),
          icon: const Icon(Broken.arrow_left_2),
        ),
        trailing: _HeaderBadge(state: state),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              _statusLine(l10n, state),
              Expanded(child: _content(l10n, state)),
              ?_bottomBar(l10n, state),
            ],
          ),
        ),
      ),
    );
  }

  /// One neutral line under the title: what the job is doing right now.
  Widget _statusLine(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final accent = state.isFailed ? cs.error : cs.onSurfaceVariant;
    final label = state.isFailed
        ? l10n.restore_screen_failed
        : state.isFinished
        ? l10n.restore_screen_done
        : state.isRunning
        ? _phaseLabel(l10n, state.phase)
        : l10n.restore_screen_waiting;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Icon(
            state.isFailed
                ? Icons.error_outline_rounded
                : _phaseIcon(state.phase),
            size: 15,
            color: accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: accent),
            ),
          ),
        ],
      ),
    );
  }

  // ── Page ───────────────────────────────────────────────────────────────

  /// One scroll: what the job is doing, what came out of the backup, the
  /// extensions it needed and the journal. There are no tabs — the report is
  /// the page, and it fills in as the restore runs.
  Widget _content(AppLocalizations l10n, RestoreProgressState state) {
    final report = state.report;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        _hero(l10n, state),
        const SizedBox(height: 18),
        _summaryCard(l10n, state),
        if (state.error != null && state.error!.isNotEmpty) ...[
          const SizedBox(height: 12),
          _errorCard(state.error!),
        ],
        if (report != null) _reportChips(l10n, report),
        if (state.isFinished) ...[
          const SizedBox(height: 12),
          _restartHint(l10n),
        ],
        const SizedBox(height: 22),
        _extensionsSection(l10n, state),
        if (report != null && report.unresolved.isNotEmpty) ...[
          const SizedBox(height: 12),
          _unresolvedCard(l10n, report.unresolved),
        ],
        const SizedBox(height: 16),
        _logRow(l10n, state),
        if (report != null) ...[
          const SizedBox(height: 10),
          _reportActions(l10n, state),
        ],
      ],
    );
  }

  /// The ring while the job runs, one result line once it is over: at 100% the
  /// progress view has nothing left to say.
  Widget _hero(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (!state.isFinished && !state.isFailed) {
      if (!state.isRunning) {
        return _plainCard(
          child: Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.restore_screen_waiting,
                  style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        );
      }
      return _runningHero(l10n, state);
    }
    final failed = state.isFailed;
    final report = state.report;
    final color = failed ? cs.error : cs.primary;
    return Row(
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.12),
          ),
          child: Icon(
            failed ? Icons.error_outline_rounded : Icons.check_rounded,
            size: 26,
            color: color,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                failed ? l10n.restore_screen_failed : l10n.restore_screen_done,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (report != null)
                Text(
                  l10n.restore_report_elapsed(_formatDuration(report.elapsed)),
                  style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _runningHero(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final detail = state.detail;
    return Column(
      children: [
        const SizedBox(height: 8),
        Center(
          child: _ProgressRing(state: state, size: 188, phaseIcon: _phaseIcon),
        ),
        const SizedBox(height: 16),
        Text(
          _phaseLabel(l10n, state.phase),
          textAlign: TextAlign.center,
          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (detail != null && detail.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            detail,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
        if (state.total > 0) ...[
          const SizedBox(height: 3),
          Text(
            l10n.restore_progress_count(state.done, state.total),
            textAlign: TextAlign.center,
            style: text.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }

  /// Repair numbers of the finished run, above the extension list.
  Widget _reportChips(AppLocalizations l10n, RestoreReport report) {
    if (report.repairedCoverCount == 0 &&
        report.migratedCount == 0 &&
        report.unresolvedCount == 0) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (report.migratedCount > 0)
            _chip(l10n.restore_report_source_migrated(report.migratedCount)),
          if (report.repairedCoverCount > 0)
            _chip(
              l10n.restore_report_source_repaired(report.repairedCoverCount),
            ),
          if (report.unresolvedCount > 0)
            _chip(
              l10n.restore_report_source_unresolved(report.unresolvedCount),
              danger: true,
            ),
        ],
      ),
    );
  }

  /// Every extension the backup named, problem first, with its real logo.
  Widget _extensionsSection(
    AppLocalizations l10n,
    RestoreProgressState state,
  ) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final report = state.report;
    final sources = state.sources.isNotEmpty
        ? state.sources
        : report == null
        ? const <RestoreSourceProgress>[]
        : _sourcesFromReport(report);
    if (sources.isEmpty) {
      return _plainCard(
        child: Row(
          children: [
            Icon(
              Icons.extension_off_rounded,
              size: 18,
              color: cs.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.restore_log_empty,
                style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    }

    final sorted = [...sources]..sort((a, b) {
      final byState = _stateRank(a.state).compareTo(_stateRank(b.state));
      if (byState != 0) return byState;
      return b.mangaCount.compareTo(a.mangaCount);
    });
    final retryable = state.missing
        .where((extension) => extension.installable)
        .toList();
    final canRetry =
        !state.isRunning &&
        retryable.isNotEmpty &&
        sources.any(
          (source) =>
              source.state == RestoreSourceState.failed ||
              source.state == RestoreSourceState.unavailable,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.restore_tab_extensions,
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              l10n.restore_extensions_summary(
                sources.where((source) => source.isInstalled).length,
                sources.length,
              ),
              style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final source in sorted)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _sourceCard(l10n, source),
          ),
        if (canRetry)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: cs.onSurface,
              side: BorderSide(
                color: cs.outlineVariant.withValues(alpha: 0.8),
              ),
            ),
            onPressed: _installing ? null : () => _install(l10n, retryable),
            icon: _installing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Broken.document_download, size: 18),
            label: Text(l10n.restore_extensions_retry),
          ),
      ],
    );
  }

  /// The report's own rows, for a state that only carries the report.
  List<RestoreSourceProgress> _sourcesFromReport(RestoreReport report) => [
    for (final source in report.sources)
      RestoreSourceProgress(
        name: source.name,
        lang: source.lang,
        mangaCount: source.mangaCount,
        chapterCount: source.chapterCount,
        historyCount: source.historyCount,
        readCount: source.readCount,
        migratedCount: source.migratedCount,
        repairedCoverCount: source.repairedCoverCount,
        unresolvedCount: source.unresolvedCount,
        state: source.installed || source.installedNow
            ? RestoreSourceState.installed
            : RestoreSourceState.unavailable,
      ),
  ];

  /// The journal, folded into one row of the report instead of a tab.
  Widget _logRow(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final count = state.log.length;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: count == 0 ? null : () => _showLog(l10n, state),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
            child: Row(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.restore_tab_log,
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '$count',
                  style: text.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_right_rounded,
                  size: 20,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showLog(AppLocalizations l10n, RestoreProgressState state) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.92,
          builder: (context, controller) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text(
                  l10n.restore_tab_log,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Divider(
                height: 1,
                color: cs.outlineVariant.withValues(alpha: 0.4),
              ),
              Expanded(
                child: ListView.builder(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: state.log.length,
                  itemBuilder: (context, index) =>
                      _logLine(state.log[state.log.length - 1 - index]),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _logLine(RestoreLogEntry entry) {
    final cs = Theme.of(context).colorScheme;
    final (color, icon) = switch (entry.level) {
      RestoreLogLevel.success => (cs.primary, Icons.check_rounded),
      // Warnings keep the neutral colour: the iconography carries the level, so
      // the log stays one accent plus the error role.
      RestoreLogLevel.warning => (
        cs.onSurfaceVariant,
        Icons.warning_amber_rounded,
      ),
      RestoreLogLevel.error => (cs.error, Icons.error_outline_rounded),
      RestoreLogLevel.info => (cs.onSurfaceVariant, Icons.circle),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              entry.message,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            _clock(entry.at),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  /// Copy / share the report.
  Widget _reportActions(AppLocalizations l10n, RestoreProgressState state) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton.icon(
          onPressed: () => _copyText(l10n, _reportText(l10n, state)),
          icon: const Icon(Broken.copy, size: 16),
          label: Text(l10n.restore_report_copy),
        ),
        const SizedBox(width: 4),
        TextButton.icon(
          onPressed: () => _exportReport(l10n, state),
          icon: const Icon(Broken.export, size: 16),
          label: Text(l10n.restore_export_report),
        ),
      ],
    );
  }

  // ── Extensions that need an action ─────────────────────────────────────

  RestoreMissingExtension? _missingFor(String name) {
    final key = normalizeSourceName(name);
    for (final extension in ref.read(restoreProgressProvider).missing) {
      if (normalizeSourceName(extension.name) == key) return extension;
    }
    return null;
  }

  Future<void> _openSite(String? site) async {
    if (site == null || site.isEmpty) return;
    final uri = Uri.tryParse(site);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Opens a pre-filled request on the extension repository.
  ///
  /// The site is what makes a port possible, so it travels with the request;
  /// the user reviews it on GitHub before anything is sent.
  Future<void> _requestExtension(
    AppLocalizations l10n,
    RestoreMissingExtension extension,
  ) async {
    final site = extension.siteUrl;
    final lines = <String>[
      '### ${l10n.restore_source_request_title}',
      '',
      '- ${l10n.restore_report_providers} : ${extension.name}',
      if (extension.lang.isNotEmpty)
        '- ${l10n.restore_source_lang} : ${extension.lang}',
      if (site != null && site.isNotEmpty)
        '- ${l10n.restore_source_site} : $site',
      '',
      l10n.restore_source_request_body,
    ];
    final uri = Uri.https(
      'github.com',
      '/ferelking242/watchtower-extensions/issues/new',
      {
        'title': '${l10n.restore_source_request_title} : ${extension.name}',
        'body': lines.join('\n'),
      },
    );
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    if (!mounted) return;
    showCenteredToast(context, l10n.restore_source_request_failed);
  }

  /// What the user can do about an extension the restore could not use: open
  /// its site, install it, or ask for it to be ported.
  Widget? _cardActions(AppLocalizations l10n, RestoreSourceProgress source) {
    final missing = _missingFor(source.name);
    if (missing == null) return null;
    final cs = Theme.of(context).colorScheme;
    final site = missing.siteUrl;
    final host = site == null ? null : Uri.tryParse(site)?.host;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (host != null && host.isNotEmpty)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: cs.onSurface,
                side: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.8),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () => _openSite(site),
              icon: const Icon(Broken.link, size: 16),
              label: Text(host, overflow: TextOverflow.ellipsis),
            ),
          if (missing.installable)
            FilledButton.tonalIcon(
              onPressed: _installing ? null : () => _install(l10n, [missing]),
              icon: const Icon(Broken.document_download, size: 16),
              label: Text(l10n.restore_source_install),
            )
          else
            FilledButton.tonalIcon(
              onPressed: () => _requestExtension(l10n, missing),
              icon: const Icon(Broken.send_2, size: 16),
              label: Text(l10n.restore_source_request),
            ),
        ],
      ),
    );
  }

  /// One neutral line saying what is left to do. The restart itself is the
  /// pinned action at the bottom of the page.
  Widget _restartHint(AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(Broken.refresh_circle, size: 17, color: cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.restore_done_restart_hint,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  /// One card, four big numbers, one accent.
  Widget _summaryCard(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final report = state.report;
    final titles =
        report?.mangaCount ??
        state.sources.fold<int>(0, (sum, source) => sum + source.mangaCount);
    final chapters =
        report?.chapterCount ??
        state.sources.fold<int>(0, (sum, source) => sum + source.chapterCount);
    final read =
        report?.readCount ??
        state.sources.fold<int>(0, (sum, source) => sum + source.readCount);
    final history =
        report?.historyCount ??
        state.sources.fold<int>(0, (sum, source) => sum + source.historyCount);
    final installed = report != null
        ? report.installedProviderCount
        : state.installedSourceCount;
    final providers = report != null
        ? report.providerCount
        : state.sources.length;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _metric(
                  value: titles,
                  label: l10n.restore_report_entries,
                  icon: Icons.menu_book_rounded,
                ),
              ),
              _metricDivider(cs),
              Expanded(
                child: _metric(
                  value: chapters,
                  label: l10n.restore_report_chapters,
                  icon: Icons.list_alt_rounded,
                ),
              ),
            ],
          ),
          Divider(
            height: 1,
            color: cs.outlineVariant.withValues(alpha: 0.35),
            indent: 14,
            endIndent: 14,
          ),
          Row(
            children: [
              Expanded(
                child: _metric(
                  value: read,
                  label: l10n.restore_report_read,
                  icon: Icons.check_circle_outline_rounded,
                ),
              ),
              _metricDivider(cs),
              Expanded(
                child: _metric(
                  value: history,
                  label: l10n.restore_report_history,
                  icon: Icons.history_rounded,
                ),
              ),
            ],
          ),
          if (providers > 0) ...[
            Divider(
              height: 1,
              color: cs.outlineVariant.withValues(alpha: 0.35),
              indent: 14,
              endIndent: 14,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.extension_rounded,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.restore_report_providers,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Text(
                    '$installed/$providers',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 54,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: installed / providers,
                        minHeight: 4,
                        backgroundColor: cs.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          state.failedSourceCount > 0 ? cs.error : cs.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metricDivider(ColorScheme cs) => Container(
    width: 1,
    height: 42,
    color: cs.outlineVariant.withValues(alpha: 0.35),
  );

  Widget _metric({
    required int value,
    required String label,
    required IconData icon,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$value',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Icon(icon, size: 17, color: cs.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _errorCard(String error) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: cs.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              error,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: cs.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Extensions ─────────────────────────────────────────────────────────

  Widget _sourceCard(AppLocalizations l10n, RestoreSourceProgress source) {
    final cs = Theme.of(context).colorScheme;
    final (label, icon, color) = switch (source.state) {
      RestoreSourceState.installed => (
        l10n.restore_report_status_installed,
        Icons.check_rounded,
        cs.onSurfaceVariant,
      ),
      RestoreSourceState.installing => (
        l10n.restore_source_state_installing,
        Icons.downloading_rounded,
        cs.primary,
      ),
      RestoreSourceState.failed => (
        l10n.restore_source_state_failed,
        Icons.error_outline_rounded,
        cs.error,
      ),
      RestoreSourceState.unavailable => (
        l10n.restore_report_status_unresolved,
        Icons.link_off_rounded,
        cs.onSurfaceVariant,
      ),
      RestoreSourceState.pending => (
        l10n.restore_source_state_pending,
        Icons.schedule_rounded,
        cs.onSurfaceVariant,
      ),
    };
    final key = normalizeSourceName(source.name);
    final expanded = _expanded.contains(key);

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() {
            if (expanded) {
              _expanded.remove(key);
            } else {
              _expanded.add(key);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SourceLogo(
                      name: source.name,
                      // No repository ships a logo for a port that no longer
                      // exists: its site icon is the closest thing to one.
                      iconUrl:
                          source.iconUrl ??
                          faviconForSite(_missingFor(source.name)?.siteUrl),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _sourceLabel(l10n, source),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            l10n.restore_report_source_counts(
                              source.mangaCount,
                              source.chapterCount,
                              source.readCount,
                              source.historyCount,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Icon(icon, size: 13, color: color),
                              const SizedBox(width: 4),
                              Text(
                                label,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: color,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
                if (source.state == RestoreSourceState.installing) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      backgroundColor: cs.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(cs.primary),
                    ),
                  ),
                ],
                if (source.error != null && source.error!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _errorLabel(l10n, source.error!),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: cs.error),
                  ),
                ],
                if (source.previews.isNotEmpty && !expanded) ...[
                  const SizedBox(height: 12),
                  _coverStrip(source),
                ],
                if (expanded) ...[
                  const SizedBox(height: 12),
                  _expandedDetails(l10n, source),
                ],
                if (source.migratedCount > 0 ||
                    source.repairedCoverCount > 0 ||
                    source.unresolvedCount > 0) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (source.migratedCount > 0)
                        _chip(
                          l10n.restore_report_source_migrated(
                            source.migratedCount,
                          ),
                        ),
                      if (source.repairedCoverCount > 0)
                        _chip(
                          l10n.restore_report_source_repaired(
                            source.repairedCoverCount,
                          ),
                        ),
                      if (source.unresolvedCount > 0)
                        _chip(
                          l10n.restore_report_source_unresolved(
                            source.unresolvedCount,
                          ),
                          danger: true,
                        ),
                    ],
                  ),
                ],
                ?_cardActions(l10n, source),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The 846 rows Mihon could not attribute have no extension name at all.
  String _sourceLabel(AppLocalizations l10n, RestoreSourceProgress source) =>
      source.name.trim().isEmpty
      ? l10n.restore_report_unknown_extension
      : source.label;

  Widget _expandedDetails(
    AppLocalizations l10n,
    RestoreSourceProgress source,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Broken.receipt_text, size: 14, color: cs.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.restore_source_details(
                  source.previewTotal,
                  source.mangaCount,
                ),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        if (source.previews.isNotEmpty) ...[
          const SizedBox(height: 10),
          _titleGrid(source),
          if (source.previews.length > _inlineTitleCount) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: cs.onSurface,
                  side: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.8),
                  ),
                ),
                onPressed: () => _showTitles(l10n, source),
                icon: const Icon(Broken.gallery, size: 17),
                label: Text(
                  l10n.restore_source_show_titles(source.previews.length),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  /// How many titles an expanded card shows in place before the sheet.
  static const _inlineTitleCount = 9;

  /// The restored titles themselves, name under each cover, so the card shows
  /// what actually came out of the backup instead of a count.
  Widget _titleGrid(RestoreSourceProgress source) {
    final previews = source.previews.take(_inlineTitleCount).toList();
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final preview in previews)
          SizedBox(
            width: 76,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 76,
                    height: 106,
                    child: _Cover(url: preview.url, title: preview.title),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  preview.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// Horizontal strip of the first covers of a collapsed card.
  Widget _coverStrip(RestoreSourceProgress source) {
    final previews = source.previews.take(6).toList();
    return SizedBox(
      height: 78,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: previews.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final preview = previews[index];
          return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 54,
              height: 78,
              child: _Cover(url: preview.url, title: preview.title),
            ),
          );
        },
      ),
    );
  }

  /// Grid of every cover kept for one extension.
  void _showTitles(AppLocalizations l10n, RestoreSourceProgress source) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.92,
          builder: (context, controller) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    _SourceLogo(
                      name: source.name,
                      iconUrl: source.iconUrl,
                      size: 34,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _sourceLabel(l10n, source),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${source.previews.length}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.58,
                      ),
                  itemCount: source.previews.length,
                  itemBuilder: (context, index) {
                    final preview = source.previews[index];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox.expand(
                              child: _Cover(
                                url: preview.url,
                                title: preview.title,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          preview.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _chip(String label, {bool danger = false}) {
    final cs = Theme.of(context).colorScheme;
    final color = danger ? cs.error : cs.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // ── Historique ─────────────────────────────────────────────────────────

  String _clock(DateTime at) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
  }

  Widget _unresolvedCard(
    AppLocalizations l10n,
    List<RestoreUnresolvedEntry> entries,
  ) {
    final cs = Theme.of(context).colorScheme;
    final preview = entries.take(30).toList();
    return _plainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.link_off_rounded, size: 17, color: cs.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.restore_report_unresolved_title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.restore_report_unresolved_body,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          ...preview.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                '${entry.title}${entry.sourceName.isEmpty ? '' : ' — ${entry.sourceName}'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          if (entries.length > preview.length)
            Text(
              '+${entries.length - preview.length}',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _copyText(
                l10n,
                [
                  for (final entry in entries)
                    '${entry.title}\t${entry.sourceName}\t${entry.link}',
                ].join('\n'),
              ),
              icon: const Icon(Broken.copy, size: 16),
              label: Text(l10n.restore_report_copy),
            ),
          ),
        ],
      ),
    );
  }

  Widget _plainCard({required Widget child}) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: child,
    );
  }

  // ── Chrome ─────────────────────────────────────────────────────────────

  /// Close / restart, pinned under the page once the job is over. The page
  /// stays on screen with its report: nothing closes it on the user's behalf.
  Widget? _bottomBar(AppLocalizations l10n, RestoreProgressState state) {
    if (!state.isFinished && !state.isFailed) return null;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.isFinished)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.restore_done_restart_hint,
                      maxLines: 2,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.pop(),
                  child: Text(l10n.restore_report_close),
                ),
              ),
              if (state.isFinished) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        RestoreNotificationService.instance.restartApp(),
                    icon: const Icon(Broken.refresh_circle, size: 18),
                    label: Text(l10n.restore_report_restart),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _install(
    AppLocalizations l10n,
    List<RestoreMissingExtension> installable,
  ) async {
    setState(() => _installing = true);
    final progress = ref.read(restoreProgressProvider.notifier);
    final installed = await ref.read(restoreJobProvider).installMissing(
      installable,
      onInstalling: (extension) =>
          progress.sourceState(extension.name, RestoreSourceState.installing),
      onInstalled: (extension) =>
          progress.sourceState(extension.name, RestoreSourceState.installed),
      onFailed: (extension, error) => progress.sourceState(
        extension.name,
        RestoreSourceState.failed,
        error: error,
      ),
    );
    if (!mounted) return;
    setState(() => _installing = false);
    showCenteredToast(
      context,
      installed > 0
          ? l10n.restore_missing_installed(installed)
          : l10n.restore_missing_unavailable,
      icon: installed > 0 ? Icons.check_circle_rounded : Icons.info_rounded,
    );
  }

  Future<void> _copyText(AppLocalizations l10n, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showCenteredToast(
      context,
      l10n.restore_missing_copied,
      icon: Icons.copy_rounded,
    );
  }

  Future<void> _exportReport(
    AppLocalizations l10n,
    RestoreProgressState state,
  ) async {
    final report = state.report;
    if (report == null) return;
    try {
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final file = File(
        p.join(dir.path, 'watchtower_restauration_$stamp.txt'),
      );
      await file.writeAsString(_reportText(l10n, state));
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: p.basename(file.path),
          sharePositionOrigin:
              box != null ? box.localToGlobal(Offset.zero) & box.size : null,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      showCenteredToast(
        context,
        l10n.restore_export_failed('$error'),
        icon: Icons.error_outline_rounded,
      );
    }
  }

  /// Plain-text account of the restore, shared or copied as is.
  String _reportText(AppLocalizations l10n, RestoreProgressState state) {
    final report = state.report;
    final buffer = StringBuffer()
      ..writeln(l10n.restore_report_title)
      ..writeln('=' * 40)
      ..writeln(
        l10n.restore_report_elapsed(
          _formatDuration(report?.elapsed ?? Duration.zero),
        ),
      )
      ..writeln();
    if (report != null) {
      buffer
        ..writeln('${l10n.restore_report_entries}: ${report.mangaCount}')
        ..writeln('${l10n.restore_report_chapters}: ${report.chapterCount}')
        ..writeln('${l10n.restore_report_read}: ${report.readCount}')
        ..writeln('${l10n.restore_report_history}: ${report.historyCount}')
        ..writeln(
          '${l10n.restore_report_providers}: '
          '${report.installedProviderCount}/${report.providerCount}',
        )
        ..writeln();
      for (final source in report.sources) {
        buffer.writeln(
          '• ${source.name.isEmpty ? l10n.restore_report_unknown_extension : source.name} (${source.lang}) — '
          '${l10n.restore_report_source_counts(source.mangaCount, source.chapterCount, source.readCount, source.historyCount)}',
        );
        if (source.migratedCount > 0) {
          buffer.writeln(
            '    ${l10n.restore_report_source_migrated(source.migratedCount)}',
          );
        }
        if (source.repairedCoverCount > 0) {
          buffer.writeln(
            '    ${l10n.restore_report_source_repaired(source.repairedCoverCount)}',
          );
        }
        if (source.unresolvedCount > 0) {
          buffer.writeln(
            '    ${l10n.restore_report_source_unresolved(source.unresolvedCount)}',
          );
        }
      }
      if (report.unresolved.isNotEmpty) {
        buffer
          ..writeln()
          ..writeln(l10n.restore_report_unresolved_title);
        for (final entry in report.unresolved) {
          buffer.writeln(
            '• ${entry.title} — ${entry.sourceName} ${entry.link}'.trim(),
          );
        }
      }
    }
    final unavailable = [
      for (final extension in state.missing)
        if (!extension.installable) extension.label,
    ];
    if (unavailable.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln(l10n.restore_report_failed_title);
      for (final extension in unavailable) {
        buffer.writeln('• $extension');
      }
    }
    return buffer.toString();
  }

  String _formatDuration(Duration duration) {
    if (duration.inMinutes >= 1) {
      return '${duration.inMinutes} min ${duration.inSeconds % 60} s';
    }
    return '${duration.inSeconds} s';
  }

  int _stateRank(RestoreSourceState state) {
    return switch (state) {
      RestoreSourceState.installing => 0,
      RestoreSourceState.failed => 1,
      RestoreSourceState.unavailable => 2,
      RestoreSourceState.pending => 3,
      RestoreSourceState.installed => 4,
    };
  }

  /// Translates the synthetic install errors sent by the job.
  String _errorLabel(AppLocalizations l10n, String error) {
    return switch (error) {
      'unpublished' => l10n.restore_source_error_unpublished,
      'repo-missing' => l10n.restore_source_error_repo,
      _ => error,
    };
  }

  IconData _phaseIcon(RestorePhase phase) {
    return switch (phase) {
      RestorePhase.reading => Broken.document_download,
      RestorePhase.parsing => Broken.folder_open,
      RestorePhase.applying => Broken.refresh_circle,
      RestorePhase.extensions => Broken.cloud_connection,
      RestorePhase.migrating => Icons.auto_fix_high_rounded,
      RestorePhase.finished => Broken.tick_circle,
      RestorePhase.failed => Broken.danger,
      RestorePhase.idle => Broken.clock,
    };
  }

  String _phaseLabel(AppLocalizations l10n, RestorePhase phase) {
    return switch (phase) {
      RestorePhase.reading => l10n.restore_phase_reading,
      RestorePhase.parsing => l10n.restore_phase_parsing,
      RestorePhase.applying => l10n.restore_phase_applying,
      RestorePhase.extensions => l10n.restore_phase_extensions,
      RestorePhase.migrating => l10n.restore_phase_migrating,
      RestorePhase.finished => l10n.restore_screen_done,
      RestorePhase.failed => l10n.restore_screen_failed,
      RestorePhase.idle => l10n.restore_screen_title,
    };
  }
}

/// Ring: the share of the whole restore inside it, phase icon under it.
class _ProgressRing extends StatelessWidget {
  const _ProgressRing({
    required this.state,
    required this.size,
    required this.phaseIcon,
  });

  final RestoreProgressState state;
  final double size;
  final IconData Function(RestorePhase) phaseIcon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final failed = state.isFailed;
    // A failed job has no meaningful ratio left: the ring turns into a plain
    // error mark instead of a spinner that never stops.
    final value = failed ? 1.0 : (state.fraction ?? 0.0);
    final color = failed ? cs.error : cs.primary;
    final stroke = size < 230 ? 10.0 : 13.0;
    final percent = (value * 100).round();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: value,
            strokeWidth: stroke,
            strokeCap: StrokeCap.round,
            backgroundColor: cs.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
          // Inset by more than the stroke so the number always sits inside the
          // ring, and scaled down rather than clipped on a narrow phone or a
          // large font scale.
          Padding(
            padding: EdgeInsets.all(stroke * 2.6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (!failed) ...[
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$percent%',
                        maxLines: 1,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Icon(
                  phaseIcon(state.phase),
                  size: failed ? 30 : 18,
                  color: failed ? cs.error : cs.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Extension logo with an initials fallback.
class _SourceLogo extends StatelessWidget {
  const _SourceLogo({
    required this.name,
    required this.iconUrl,
    this.size = 44,
  });

  final String name;
  final String? iconUrl;
  final double size;

  String get _initials {
    final words = name
        .replaceAll(RegExp(r'[^A-Za-z0-9 ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2);
    final letters = words.map((word) => word[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final url = (iconUrl ?? '').trim();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      clipBehavior: Clip.antiAlias,
      child: url.isEmpty
          ? Center(
              child: Text(
                _initials,
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.32,
                ),
              ),
            )
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => Center(
                child: Text(
                  _initials,
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    fontSize: size * 0.32,
                  ),
                ),
              ),
              placeholder: (_, _) => const SizedBox.shrink(),
            ),
    );
  }
}

/// One cover with a graceful placeholder.
///
/// A title the backup stored without artwork (or whose URL no longer resolves)
/// keeps its initials, so the strip and the grid stay readable instead of
/// turning into a row of empty grey boxes.
class _Cover extends StatelessWidget {
  const _Cover({required this.url, required this.title});

  final String? url;
  final String title;

  String get _initials {
    final words = title
        .replaceAll(RegExp(r'[^A-Za-z0-9À-ÿ ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2);
    final letters = words.map((word) => word[0].toUpperCase()).join();
    return letters.isEmpty ? '' : letters;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final image = (url ?? '').trim();
    if (image.isEmpty) return _placeholder(context, cs);
    // The library's own provider, not a bare CachedNetworkImage: it retries,
    // follows the Cloudflare panel and replays the request through a client
    // whose fingerprint a CDN accepts. Extension thumbnails answered 403 to the
    // plain loader, so those strips sat on empty boxes for ever.
    return Stack(
      fit: StackFit.expand,
      children: [
        _placeholder(context, cs),
        Image(
          image: CustomExtendedNetworkImageProvider(image),
          fit: BoxFit.cover,
          frameBuilder: (context, child, frame, sync) =>
              sync || frame != null ? child : const SizedBox.shrink(),
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _placeholder(BuildContext context, ColorScheme cs) {
    return Container(
      color: cs.surfaceContainerHighest,
      alignment: Alignment.center,
      child: _initials.isEmpty
          ? Icon(
              Icons.menu_book_rounded,
              size: 20,
              color: cs.onSurfaceVariant,
            )
          : Text(
              _initials,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
    );
  }
}

/// Compact extension counter in the app bar.
///
/// Sized by its own content: an action slot gives it a bounded height and an
/// unbounded width, so anything that expands would be clipped by the app bar.
class _HeaderBadge extends StatelessWidget {
  const _HeaderBadge({required this.state});

  final RestoreProgressState state;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (state.sources.isEmpty) return const SizedBox.shrink();
    final failed = state.failedSourceCount > 0 || state.isFailed;
    final color = failed ? cs.error : cs.onSurfaceVariant;
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${state.installedSourceCount}/${state.sources.length}',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 5),
          Icon(Icons.extension_rounded, size: 14, color: color),
        ],
      ),
    );
  }
}
