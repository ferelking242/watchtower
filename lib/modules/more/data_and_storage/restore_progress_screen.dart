import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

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
  final Set<String> _expanded = {};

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
                _headerSubtitle(l10n, state),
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

  String _headerSubtitle(AppLocalizations l10n, RestoreProgressState state) {
    if (state.isFailed) return l10n.restore_screen_failed;
    if (state.isFinished) return l10n.restore_screen_done;
    if (state.isRunning) return _phaseLabel(l10n, state.phase);
    return l10n.restore_screen_waiting;
  }

  // ── Dock ───────────────────────────────────────────────────────────────

  Widget _dock(AppLocalizations l10n, RestoreProgressState state) {
    final items = <(IconData, String, int?)>[
      (Icons.timeline_rounded, l10n.restore_tab_progress, null),
      (
        Icons.extension_rounded,
        l10n.restore_tab_extensions,
        state.failedSourceCount == 0 ? null : state.failedSourceCount,
      ),
      (Icons.history_rounded, l10n.restore_tab_log, null),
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
                            ? cs.onPrimary.withValues(alpha: 0.24)
                            : cs.error.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$badge',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(
                              color: selected ? cs.onPrimary : cs.error,
                              fontWeight: FontWeight.w800,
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final ringSize = (constraints.maxWidth * 0.66).clamp(200.0, 320.0);
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            Center(
              child: _ProgressRing(
                state: state,
                size: ringSize,
                phaseIcon: _phaseIcon,
              ),
            ),
            const SizedBox(height: 20),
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
              const SizedBox(height: 4),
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
            if (state.total > 0) ...[
              const SizedBox(height: 4),
              Text(
                l10n.restore_progress_count(state.done, state.total),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 22),
            _statStrip(l10n, state),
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
          ],
        );
      },
    );
  }

  /// Five coloured tiles: the numbers of the restore at a glance.
  Widget _statStrip(AppLocalizations l10n, RestoreProgressState state) {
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

    final tiles = <(IconData, Color, String, String)>[
      (Icons.menu_book_rounded, const Color(0xFF6C8CFF), '$titles', l10n.restore_report_entries),
      (Icons.list_alt_rounded, const Color(0xFFB07CFF), '$chapters', l10n.restore_report_chapters),
      (Icons.check_circle_rounded, const Color(0xFF3DDC97), '$read', l10n.restore_report_read),
      (Icons.history_rounded, const Color(0xFFFFB020), '$history', l10n.restore_report_history),
      (
        Icons.extension_rounded,
        const Color(0xFF2FD3E1),
        '$installed/$providers',
        l10n.restore_report_providers,
      ),
    ];

    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        itemCount: tiles.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final (icon, color, value, label) = tiles[index];
          return Container(
            width: 132,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withValues(alpha: 0.22),
                  color.withValues(alpha: 0.06),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 17, color: color),
                ),
                const Spacer(),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Extensions ─────────────────────────────────────────────────────────

  Widget _extensionsTabView(
    AppLocalizations l10n,
    RestoreProgressState state,
  ) {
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

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      itemCount: sources.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          final cs = Theme.of(context).colorScheme;
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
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
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: cs.error,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                  ],
                ),
                if (canRetry) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _installing
                        ? null
                        : () => _install(l10n, retryable),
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
              ],
            ),
          );
        }
        final source = sources[index - 1];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _sourceCard(l10n, source),
        );
      },
    );
  }

  Widget _sourceCard(AppLocalizations l10n, RestoreSourceProgress source) {
    final cs = Theme.of(context).colorScheme;
    final (color, label, icon) = switch (source.state) {
      RestoreSourceState.installed => (
        const Color(0xFF3DDC97),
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
    final key = normalizeSourceName(source.name);
    final expanded = _expanded.contains(key);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.16),
            cs.surfaceContainerHigh.withValues(alpha: 0.45),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.30)),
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
                      iconUrl: source.iconUrl,
                      color: color,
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
                                ?.copyWith(fontWeight: FontWeight.w700),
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
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 12, color: color),
                              const SizedBox(width: 4),
                              Text(
                                label,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: color,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Icon(
                          expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: cs.onSurfaceVariant,
                        ),
                      ],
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
                    _errorLabel(l10n, source.error!),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: cs.error),
                  ),
                ],
                if (source.previews.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _coverStrip(l10n, source),
                ],
                if (expanded) ...[
                  const SizedBox(height: 12),
                  _expandedDetails(l10n, source, color),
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
                          l10n.restore_report_source_migrated(
                            source.migratedCount,
                          ),
                          cs.primary,
                        ),
                      if (source.repairedCoverCount > 0)
                        _miniChip(
                          l10n.restore_report_source_repaired(
                            source.repairedCoverCount,
                          ),
                          const Color(0xFF3DDC97),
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
    Color color,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cs.onSurface.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Broken.receipt_text, size: 14, color: color),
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
        ),
        if (source.previews.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _showTitles(l10n, source),
              icon: const Icon(Broken.gallery, size: 17),
              label: Text(l10n.restore_source_show_titles(source.previews.length)),
            ),
          ),
        ],
      ],
    );
  }

  /// Horizontal strip of the first covers of an extension.
  Widget _coverStrip(AppLocalizations l10n, RestoreSourceProgress source) {
    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: source.previews.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final preview = source.previews[index];
          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 70,
              height: 104,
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
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Row(
                  children: [
                    _SourceLogo(
                      name: source.name,
                      iconUrl: source.iconUrl,
                      color: cs.primary,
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
                      l10n.restore_source_show_titles(source.previews.length),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 0.62,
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
                        const SizedBox(height: 4),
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
          RestoreLogLevel.success => (
            const Color(0xFF3DDC97),
            Icons.check_circle_rounded,
          ),
          RestoreLogLevel.warning => (const Color(0xFFFFB020), Icons.warning_amber_rounded),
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
    final cs = Theme.of(context).colorScheme;
    final unavailable = [
      for (final extension in state.missing)
        if (!extension.installable) extension.label,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.restore_report_title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    l10n.restore_report_elapsed(
                      _formatDuration(report.elapsed),
                    ),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            _ReportAction(
              icon: Broken.copy,
              label: l10n.restore_report_copy,
              onTap: () => _copyText(l10n, _reportText(l10n, state)),
            ),
            const SizedBox(width: 8),
            _ReportAction(
              icon: Broken.export,
              label: l10n.restore_export_report,
              onTap: () => _exportReport(l10n, state),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _statStrip(l10n, RestoreProgressState(report: report)),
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
                  const Color(0xFF3DDC97),
                ),
              if (report.unresolvedCount > 0)
                _miniChip(
                  l10n.restore_report_source_unresolved(report.unresolvedCount),
                  cs.error,
                ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        Text(
          l10n.restore_report_section_sources,
          style: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final source in report.sources) ...[
          _sourceCard(l10n, _sourceFromReport(source)),
          const SizedBox(height: 10),
        ],
        if (unavailable.isNotEmpty) ...[
          const SizedBox(height: 4),
          _failedInstallsCard(l10n, unavailable),
        ],
        if (report.unresolved.isNotEmpty) ...[
          const SizedBox(height: 14),
          _unresolvedCard(l10n, report.unresolved),
        ],
      ],
    );
  }

  RestoreSourceProgress _sourceFromReport(RestoreSourceReport source) {
    final live = _liveSource(source.name);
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
      iconUrl: live?.iconUrl,
      previews: live?.previews ?? const [],
      previewTotal: live?.previewTotal ?? 0,
      state: source.installed || source.installedNow
          ? RestoreSourceState.installed
          : RestoreSourceState.unavailable,
    );
  }

  RestoreSourceProgress? _liveSource(String name) {
    final key = normalizeSourceName(name);
    for (final source in ref.read(restoreProgressProvider).sources) {
      if (normalizeSourceName(source.name) == key) return source;
    }
    return null;
  }

  Widget _failedInstallsCard(AppLocalizations l10n, List<String> extensions) {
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
              onPressed: () => _copyText(l10n, extensions.join('\n')),
              icon: const Icon(Broken.copy, size: 17),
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
              onPressed: () => _copyText(
                l10n,
                [
                  for (final entry in entries)
                    '${entry.title}\t${entry.sourceName}\t${entry.link}',
                ].join('\n'),
              ),
              icon: const Icon(Broken.copy, size: 17),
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
    if (state.isRunning) return null;
    if (!state.isFinished && !state.isFailed) return null;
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
      ..writeln(l10n.restore_report_elapsed(_formatDuration(report?.elapsed ?? Duration.zero)))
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

/// Big determinate ring: percentage inside, phase icon under it.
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
    final fraction = state.fraction;
    final color = state.isFailed ? cs.error : cs.primary;
    final stroke = size < 240 ? 14.0 : 18.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [color.withValues(alpha: 0.18), Colors.transparent],
                stops: const [0.62, 1],
              ),
            ),
            child: const SizedBox.expand(),
          ),
          Padding(
            padding: EdgeInsets.all(stroke),
            child: CircularProgressIndicator(
              value: fraction,
              strokeWidth: stroke,
              strokeCap: StrokeCap.round,
              backgroundColor: cs.onSurface.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                fraction == null ? '—' : '${(fraction * 100).round()}%',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Icon(phaseIcon(state.phase), size: 22, color: color),
            ],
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
    required this.color,
    this.size = 46,
  });

  final String name;
  final String? iconUrl;
  final Color color;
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
    final url = (iconUrl ?? '').trim();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      clipBehavior: Clip.antiAlias,
      child: url.isEmpty
          ? Center(
              child: Text(
                _initials,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: size * 0.34,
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
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: size * 0.34,
                  ),
                ),
              ),
              placeholder: (_, _) => Center(
                child: SizedBox(
                  width: size * 0.35,
                  height: size * 0.35,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
              ),
            ),
    );
  }
}

/// One cover with a graceful placeholder.
class _Cover extends StatelessWidget {
  const _Cover({required this.url, required this.title});

  final String? url;
  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final image = (url ?? '').trim();
    if (image.isEmpty) return _placeholder(cs);
    return CachedNetworkImage(
      imageUrl: image,
      fit: BoxFit.cover,
      errorWidget: (_, _, _) => _placeholder(cs),
      placeholder: (_, _) => Container(
        color: cs.onSurface.withValues(alpha: 0.06),
      ),
    );
  }

  Widget _placeholder(ColorScheme cs) {
    return Container(
      color: cs.onSurface.withValues(alpha: 0.06),
      alignment: Alignment.center,
      child: Icon(Icons.menu_book_rounded, size: 20, color: cs.onSurfaceVariant),
    );
  }
}

/// Square icon+label action used in the report header.
class _ReportAction extends StatelessWidget {
  const _ReportAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
          ),
          child: Icon(icon, size: 20, color: cs.primary),
        ),
      ),
    );
  }
}

/// Compact extension counter in the app bar.
class _HeaderBadge extends StatelessWidget {
  const _HeaderBadge({required this.state});

  final RestoreProgressState state;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (state.sources.isEmpty) return const SizedBox.shrink();
    final color = state.isFailed
        ? cs.error
        : state.failedSourceCount > 0
        ? const Color(0xFFFFB020)
        : cs.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.extension_rounded, size: 13, color: color),
              const SizedBox(width: 5),
              Text(
                '${state.installedSourceCount}/${state.sources.length}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
