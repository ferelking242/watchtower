import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_job.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_report.dart';
import 'package:watchtower/services/restore_notification_service.dart';
import 'package:watchtower/widgets/centered_toast.dart';

/// Full-page face of a running restore.
///
/// The import is a long job — tens of thousands of chapters and dozens of
/// extensions — so it owns a page instead of a modal: the system notification
/// mirrors the same state, and the dock keeps the progress, the extension
/// list, the log and the final report one tap apart.
class RestoreProgressScreen extends ConsumerStatefulWidget {
  const RestoreProgressScreen({super.key});

  @override
  ConsumerState<RestoreProgressScreen> createState() =>
      _RestoreProgressScreenState();
}

class _RestoreProgressScreenState extends ConsumerState<RestoreProgressScreen> {
  static const _progressTab = 0;
  static const _extensionsTab = 1;
  static const _logTab = 2;
  static const _reportTab = 3;

  int _tab = _progressTab;
  bool _installing = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(restoreProgressProvider);

    ref.listen<RestoreProgressState>(restoreProgressProvider, (previous, next) {
      if (next.isFinished && previous?.isFinished != true) {
        setState(() => _tab = _reportTab);
      } else if (next.phase == RestorePhase.extensions &&
          previous?.phase != RestorePhase.extensions &&
          _tab == _progressTab) {
        // The extension list is the useful view while they install; a manual
        // choice is never overridden.
        setState(() => _tab = _extensionsTab);
      }
    });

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
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonLabel,
            onPressed: state.isRunning
                ? () => showCenteredToast(
                    context,
                    l10n.restore_background_hint,
                    icon: Icons.cloud_sync_rounded,
                  )
                : () => context.pop(),
            icon: const Icon(Icons.close_rounded),
          ),
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.restore_screen_title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                state.isFailed
                    ? l10n.restore_screen_failed
                    : state.isFinished
                    ? l10n.restore_screen_done
                    : state.isRunning
                    ? _phaseLabel(l10n, state.phase)
                    : l10n.restore_screen_waiting,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [_HeaderBadge(state: state)],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              _dock(l10n, state),
              Expanded(child: _tabBody(l10n, state)),
            ],
          ),
        ),
        bottomNavigationBar: _bottomBar(l10n, state),
      ),
    );
  }

  // ── Dock ───────────────────────────────────────────────────────────────

  Widget _dock(AppLocalizations l10n, RestoreProgressState state) {
    final items = <(IconData, String, String?)>[
      (Icons.timeline_rounded, l10n.restore_tab_progress, null),
      (
        Icons.extension_rounded,
        l10n.restore_tab_extensions,
        state.sources.isEmpty ? null : '${state.sources.length}',
      ),
      (
        Icons.history_rounded,
        l10n.restore_tab_log,
        state.log.isEmpty ? null : '${state.log.length}',
      ),
      (Icons.receipt_long_rounded, l10n.restore_tab_report, null),
    ];
    return SizedBox(
      height: 58,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (icon, label, badge) = items[index];
          final selected = _tab == index;
          final cs = Theme.of(context).colorScheme;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _tab = index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? cs.primary
                    : cs.onSurface.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 17,
                    color: selected ? cs.onPrimary : cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: selected ? cs.onPrimary : cs.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? cs.onPrimary.withValues(alpha: 0.22)
                            : cs.onSurface.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badge,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(
                              color: selected
                                  ? cs.onPrimary
                                  : cs.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tabBody(AppLocalizations l10n, RestoreProgressState state) {
    return switch (_tab) {
      _extensionsTab => _extensionsTabView(l10n, state),
      _logTab => _logTabView(l10n, state),
      _reportTab => _reportTabView(l10n, state),
      _ => _progressTabView(l10n, state),
    };
  }

  // ── Progression ────────────────────────────────────────────────────────

  Widget _progressTabView(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final detail = state.detail;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        Center(child: _ProgressRing(state: state, phaseIcon: _phaseIcon)),
        const SizedBox(height: 22),
        Text(
          state.isFailed
              ? l10n.restore_screen_failed
              : state.isFinished
              ? l10n.restore_screen_done
              : state.isRunning
              ? _phaseLabel(l10n, state.phase)
              : l10n.restore_screen_title,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (detail != null && detail.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            detail,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          state.total > 0
              ? l10n.restore_progress_count(state.done, state.total)
              : l10n.restore_screen_waiting,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: cs.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 22),
        _statWrap(l10n, state),
        if (state.error != null && state.error!.isNotEmpty) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.errorContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cs.error.withValues(alpha: 0.22)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Broken.danger, size: 18, color: cs.error),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    state.error!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (state.isRunning) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              Icon(
                Icons.cloud_sync_rounded,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.restore_background_hint,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _statWrap(AppLocalizations l10n, RestoreProgressState state) {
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
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _statTile(l10n.restore_report_entries, '$titles'),
        _statTile(l10n.restore_report_chapters, '$chapters'),
        _statTile(l10n.restore_report_read, '$read'),
        _statTile(l10n.restore_report_history, '$history'),
        _statTile(
          l10n.restore_report_providers,
          report != null
              ? '${report.installedProviderCount}/${report.providerCount}'
              : '${state.installedSourceCount}/${state.sources.length}',
        ),
      ],
    );
  }

  Widget _statTile(String label, String value) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 104,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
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

  // ── Extensions ─────────────────────────────────────────────────────────

  Widget _extensionsTabView(
    AppLocalizations l10n,
    RestoreProgressState state,
  ) {
    final cs = Theme.of(context).colorScheme;
    if (state.sources.isEmpty) {
      return _emptyState(
        icon: Icons.extension_off_rounded,
        message: l10n.restore_log_empty,
      );
    }
    final sources = [...state.sources]..sort((a, b) {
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
        state.sources.any(
          (source) =>
              source.state == RestoreSourceState.failed ||
              source.state == RestoreSourceState.unavailable,
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.restore_extensions_summary(
                    state.installedSourceCount,
                    state.sources.length,
                  ),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (state.failedSourceCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: cs.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${state.failedSourceCount}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: cs.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (canRetry) ...[
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _installing ? null : () => _install(l10n, retryable),
              icon: _installing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 18),
              label: Text(l10n.restore_extensions_retry),
            ),
          ),
          const SizedBox(height: 10),
        ],
        for (final source in sources) ...[
          _sourceCard(l10n, source),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _sourceCard(AppLocalizations l10n, RestoreSourceProgress source) {
    final cs = Theme.of(context).colorScheme;
    final (color, label, icon) = switch (source.state) {
      RestoreSourceState.installed => (
        cs.primary,
        l10n.restore_report_status_installed,
        Icons.check_circle_rounded,
      ),
      RestoreSourceState.installing => (
        cs.tertiary,
        l10n.restore_source_state_installing,
        Icons.downloading_rounded,
      ),
      RestoreSourceState.failed => (
        cs.error,
        l10n.restore_source_state_failed,
        Icons.error_rounded,
      ),
      RestoreSourceState.unavailable => (
        cs.outline,
        l10n.restore_report_status_unresolved,
        Icons.link_off_rounded,
      ),
      RestoreSourceState.pending => (
        cs.onSurfaceVariant,
        l10n.restore_source_state_pending,
        Icons.schedule_rounded,
      ),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      source.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l10n.restore_report_source_counts(
                        source.mangaCount,
                        source.chapterCount,
                        source.readCount,
                        source.historyCount,
                      ),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (source.state == RestoreSourceState.installing) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 4,
                backgroundColor: cs.onSurface.withValues(alpha: 0.06),
                valueColor: AlwaysStoppedAnimation<Color>(cs.tertiary),
              ),
            ),
          ],
          if (source.error != null && source.error!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              source.error!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.error),
            ),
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
                  _miniChip(
                    l10n.restore_report_source_migrated(source.migratedCount),
                    cs.primary,
                  ),
                if (source.repairedCoverCount > 0)
                  _miniChip(
                    l10n.restore_report_source_repaired(
                      source.repairedCoverCount,
                    ),
                    cs.tertiary,
                  ),
                if (source.unresolvedCount > 0)
                  _miniChip(
                    l10n.restore_report_source_unresolved(
                      source.unresolvedCount,
                    ),
                    cs.error,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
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

  Widget _logTabView(AppLocalizations l10n, RestoreProgressState state) {
    if (state.log.isEmpty) {
      return _emptyState(
        icon: Icons.history_rounded,
        message: l10n.restore_log_empty,
      );
    }
    final entries = state.log.reversed.toList();
    final cs = Theme.of(context).colorScheme;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      itemCount: entries.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        color: cs.onSurface.withValues(alpha: 0.05),
      ),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final (color, icon) = switch (entry.level) {
          RestoreLogLevel.success => (cs.primary, Icons.check_circle_rounded),
          RestoreLogLevel.warning => (cs.tertiary, Icons.warning_amber_rounded),
          RestoreLogLevel.error => (cs.error, Icons.error_rounded),
          RestoreLogLevel.info => (cs.onSurfaceVariant, Icons.circle),
        };
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 15, color: color),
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
      },
    );
  }

  String _clock(DateTime at) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
  }

  // ── Compte rendu ───────────────────────────────────────────────────────

  Widget _reportTabView(AppLocalizations l10n, RestoreProgressState state) {
    final report = state.report;
    if (report == null) {
      return _emptyState(
        icon: Icons.receipt_long_rounded,
        message: l10n.restore_report_pending,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      children: [
        _reportSection(l10n, report),
        if (state.missing.isNotEmpty) ...[
          const SizedBox(height: 14),
          _failedInstallsCard(
            l10n,
            [
              for (final extension in state.missing)
                if (!extension.installable) extension.label,
            ],
          ),
        ],
        if (report.unresolved.isNotEmpty) ...[
          const SizedBox(height: 14),
          _unresolvedCard(l10n, report.unresolved),
        ],
      ],
    );
  }

  Widget _reportSection(AppLocalizations l10n, RestoreReport report) {
    final cs = Theme.of(context).colorScheme;
    final sources = report.sources;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.receipt_long_rounded, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.restore_report_title,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              l10n.restore_report_elapsed(_formatDuration(report.elapsed)),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _statWrap(l10n, RestoreProgressState(report: report)),
        if (report.repairedCoverCount > 0 ||
            report.migratedCount > 0 ||
            report.unresolvedCount > 0) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (report.migratedCount > 0)
                _miniChip(
                  l10n.restore_report_source_migrated(report.migratedCount),
                  cs.primary,
                ),
              if (report.repairedCoverCount > 0)
                _miniChip(
                  l10n.restore_report_source_repaired(report.repairedCoverCount),
                  cs.tertiary,
                ),
              if (report.unresolvedCount > 0)
                _miniChip(
                  l10n.restore_report_source_unresolved(report.unresolvedCount),
                  cs.error,
                ),
            ],
          ),
        ],
        if (sources.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            l10n.restore_report_section_sources,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final source in sources) ...[
            _sourceCard(l10n, _sourceFromReport(source)),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }

  RestoreSourceProgress _sourceFromReport(RestoreSourceReport source) {
    return RestoreSourceProgress(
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
    );
  }

  Widget _failedInstallsCard(AppLocalizations l10n, List<String> extensions) {
    if (extensions.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.extension_off_rounded, size: 18, color: cs.tertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.restore_report_failed_title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...extensions.map(
            (extension) => Text(
              '• $extension',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _copyLines(l10n, extensions),
              icon: const Icon(Icons.copy_rounded, size: 17),
              label: Text(l10n.restore_report_copy),
            ),
          ),
        ],
      ),
    );
  }

  Widget _unresolvedCard(
    AppLocalizations l10n,
    List<RestoreUnresolvedEntry> entries,
  ) {
    final cs = Theme.of(context).colorScheme;
    final preview = entries.take(30).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.error.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.link_off_rounded, size: 18, color: cs.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.restore_report_unresolved_title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.restore_report_unresolved_body,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cs.onErrorContainer),
          ),
          const SizedBox(height: 6),
          ...preview.map(
            (entry) => Text(
              '• ${entry.title}${entry.sourceName.isEmpty ? '' : ' — ${entry.sourceName}'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (entries.length > preview.length)
            Text(
              '+${entries.length - preview.length}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _copyLines(l10n, [
                for (final entry in entries)
                  '${entry.title}\t${entry.sourceName}\t${entry.link}',
              ]),
              icon: const Icon(Icons.copy_rounded, size: 17),
              label: Text(l10n.restore_report_copy),
            ),
          ),
        ],
      ),
    );
  }

  // ── Chrome ─────────────────────────────────────────────────────────────

  Widget _emptyState({required IconData icon, required String message}) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: cs.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _bottomBar(AppLocalizations l10n, RestoreProgressState state) {
    if (state.isFinished || state.isFailed) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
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
        ),
      );
    }
    if (!state.isRunning) return null;
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                l10n.restore_background_hint,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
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

  Future<void> _copyLines(AppLocalizations l10n, List<String> lines) async {
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (!mounted) return;
    showCenteredToast(
      context,
      l10n.restore_missing_copied,
      icon: Icons.copy_rounded,
    );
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

/// Circular progress of the restore: a real ring with the percentage inside.
///
/// The old header used a looping Lottie file, which read as an endless spinner
/// even when the job was 80% done. This one is determinate as soon as a total
/// is known and only turns while the backup is being read.
class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.state, required this.phaseIcon});

  final RestoreProgressState state;
  final IconData Function(RestorePhase) phaseIcon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fraction = state.fraction;
    final color = state.isFailed ? cs.error : cs.primary;
    return SizedBox(
      width: 208,
      height: 208,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [color.withValues(alpha: 0.16), Colors.transparent],
                stops: const [0.55, 1],
              ),
            ),
            child: const SizedBox.expand(),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraction ?? 0),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => CircularProgressIndicator(
                value: fraction == null ? null : value,
                strokeWidth: 13,
                strokeCap: StrokeCap.round,
                backgroundColor: cs.onSurface.withValues(alpha: 0.07),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                fraction == null ? '—' : '${(fraction * 100).round()}%',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Icon(phaseIcon(state.phase), size: 20, color: color),
            ],
          ),
        ],
      ),
    );
  }
}

/// Small status pill in the app bar.
class _HeaderBadge extends StatelessWidget {
  const _HeaderBadge({required this.state});

  final RestoreProgressState state;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = state.isFailed
        ? cs.error
        : state.isFinished
        ? cs.primary
        : cs.tertiary;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Center(
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [
              BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 8),
            ],
          ),
        ),
      ),
    );
  }
}
