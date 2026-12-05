import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_job.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_report.dart';
import 'package:watchtower/services/restore_notification_service.dart';
import 'package:watchtower/widgets/centered_toast.dart';

/// The in-app face of a running restore.
///
/// Opened automatically when a restore starts and from the notification's
/// "Voir" action when the app was in the background. It reads the shared
/// [restoreProgressProvider], so it always mirrors the real write loop rather
/// than a fake timer.
class RestoreProgressScreen extends ConsumerStatefulWidget {
  const RestoreProgressScreen({super.key});

  @override
  ConsumerState<RestoreProgressScreen> createState() =>
      _RestoreProgressScreenState();
}

class _RestoreProgressScreenState extends ConsumerState<RestoreProgressScreen> {
  bool _installing = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(restoreProgressProvider);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PopScope(
      // A restore that is still repairing covers and providers must not be
      // dismissed by the back gesture: leaving the box is what made the import
      // look finished while half the library still had placeholder covers.
      canPop: !state.isRunning,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: Stack(
          fit: StackFit.expand,
          children: [
            _RestoreBackdrop(cs: cs, isDark: isDark),
            BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: ColoredBox(
                color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.05),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Container(
                      decoration: BoxDecoration(
                        color: cs.surface.withValues(
                          alpha: isDark ? 0.68 : 0.76,
                        ),
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(
                          color: cs.onSurface.withValues(
                            alpha: isDark ? 0.14 : 0.08,
                          ),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.38 : 0.14,
                            ),
                            blurRadius: 44,
                            offset: const Offset(0, 20),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(32),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _header(l10n, state),
                              const SizedBox(height: 18),
                              _body(l10n, state),
                              if (state.isFinished && state.report != null) ...[
                                const SizedBox(height: 18),
                                _reportSection(l10n, state.report!),
                              ] else if (state.isFinished &&
                                  state.missing.isNotEmpty) ...[
                                const SizedBox(height: 18),
                                _missingSection(l10n, state),
                              ],
                              const SizedBox(height: 22),
                              _actions(l10n, state),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final asset = state.isFailed
        ? 'assets/animations/error.json'
        : state.isFinished
        ? 'assets/animations/success.json'
        : state.isRunning
        ? 'assets/animations/loading.json'
        : 'assets/animations/empty.json';
    final title = state.isFailed
        ? l10n.restore_screen_failed
        : state.isFinished
        ? l10n.restore_screen_done
        : state.isRunning
        ? l10n.restore_screen_running
        : l10n.restore_screen_title;
    final detail = state.error ?? state.detail;

    return Column(
      children: [
        Container(
          width: 136,
          height: 136,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cs.primary.withValues(alpha: 0.09),
            border: Border.all(color: cs.primary.withValues(alpha: 0.12)),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: Lottie.asset(
              asset,
              key: ValueKey(asset),
              repeat: state.isRunning,
              fit: BoxFit.contain,
            ),
          ),
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Text(
            title,
            key: ValueKey(title),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 8),
        if (state.isRunning || state.isFailed)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: cs.primary.withValues(alpha: 0.16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_phaseIcon(state.phase), size: 14, color: cs.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    detail?.isNotEmpty == true
                        ? detail!
                        : _phaseLabel(l10n, state.phase),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: cs.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _body(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final fraction = state.fraction;

    if (!state.isRunning) {
      final message = state.error;
      if (message == null || message.isEmpty) return const SizedBox.shrink();
      return Container(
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
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                state.total > 0
                    ? l10n.restore_progress_count(state.done, state.total)
                    : l10n.restore_screen_waiting,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (fraction != null)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: fraction),
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => Text(
                  '${(value * 100).round()}%',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: fraction ?? 0),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => LinearProgressIndicator(
              value: fraction == null ? null : value,
              minHeight: 10,
              backgroundColor: cs.onSurface.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(cs.primary),
            ),
          ),
        ),
      ],
    );
  }

  Widget _missingSection(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final installable = state.missing
        .where((extension) => extension.installable)
        .toList();
    final unavailable = state.missing
        .where((extension) => !extension.installable)
        .toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.extension_rounded, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.restore_missing_title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.restore_missing_body,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          if (installable.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...installable.map(
              (extension) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.download_for_offline_outlined,
                      size: 15,
                      color: cs.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(extension.label)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _installing
                    ? null
                    : () => _install(l10n, installable),
                icon: _installing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  _installing
                      ? l10n.restore_missing_installing
                      : l10n.restore_missing_install,
                ),
              ),
            ),
          ],
          if (unavailable.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              l10n.restore_missing_unavailable,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            ...unavailable.map(
              (extension) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: Text(
                  '• ${extension.label}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _copyUnavailable(l10n, unavailable),
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: Text(l10n.restore_missing_copy),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Final account of the import: what each extension contributed, which
  /// providers are now usable, and what could not be repaired.
  Widget _reportSection(AppLocalizations l10n, RestoreReport report) {
    final cs = Theme.of(context).colorScheme;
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
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _statTile(l10n.restore_report_entries, '${report.mangaCount}'),
            _statTile(l10n.restore_report_chapters, '${report.chapterCount}'),
            _statTile(l10n.restore_report_read, '${report.readCount}'),
            _statTile(l10n.restore_report_history, '${report.historyCount}'),
            _statTile(
              l10n.restore_report_providers,
              '${report.installedProviderCount}/${report.providerCount}',
            ),
          ],
        ),
        if (report.sources.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            l10n.restore_report_section_sources,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ...report.sources.map((source) => _sourceRow(l10n, source)),
        ],
        if (report.failedInstalls.isNotEmpty) ...[
          const SizedBox(height: 12),
          _failedInstallsCard(l10n, report.failedInstalls),
        ],
        if (report.unresolved.isNotEmpty) ...[
          const SizedBox(height: 12),
          _unresolvedCard(l10n, report.unresolved),
        ],
        const SizedBox(height: 12),
        Text(
          l10n.restore_report_elapsed(_formatDuration(report.elapsed)),
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _statTile(String label, String value) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 118,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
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

  Widget _sourceRow(AppLocalizations l10n, RestoreSourceReport source) {
    final cs = Theme.of(context).colorScheme;
    final (Color color, String label, IconData icon) = switch (source.status) {
      RestoreSourceStatus.installed => (
        cs.primary,
        l10n.restore_report_status_installed,
        Icons.check_circle_rounded,
      ),
      RestoreSourceStatus.installedNow => (
        cs.tertiary,
        l10n.restore_report_status_installed_now,
        Icons.download_done_rounded,
      ),
      RestoreSourceStatus.migrated => (
        cs.secondary,
        l10n.restore_report_status_migrated,
        Icons.swap_horiz_rounded,
      ),
      RestoreSourceStatus.unresolved => (
        cs.error,
        l10n.restore_report_status_unresolved,
        Icons.link_off_rounded,
      ),
    };
    final extras = <String>[
      if (source.migratedCount > 0)
        l10n.restore_report_source_migrated(source.migratedCount),
      if (source.repairedCoverCount > 0)
        l10n.restore_report_source_repaired(source.repairedCoverCount),
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.label.isEmpty
                      ? l10n.restore_report_unknown_extension
                      : source.label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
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
                if (extras.isNotEmpty)
                  Text(
                    extras,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: color),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
    );
  }

  Widget _failedInstallsCard(AppLocalizations l10n, List<String> extensions) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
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
    final preview = entries.take(20).toList();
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

  String _formatDuration(Duration duration) {
    if (duration.inMinutes >= 1) {
      return '${duration.inMinutes} min ${duration.inSeconds % 60} s';
    }
    return '${duration.inSeconds} s';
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

  Widget _actions(AppLocalizations l10n, RestoreProgressState state) {
    if (state.isFinished || state.isFailed) {
      return Row(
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
      );
    }

    if (state.isRunning) {
      final cs = Theme.of(context).colorScheme;
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              l10n.restore_report_keep_open,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ],
      );
    }

    return Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: () => context.pop(),
        child: Text(MaterialLocalizations.of(context).closeButtonLabel),
      ),
    );
  }

  IconData _phaseIcon(RestorePhase phase) {
    switch (phase) {
      case RestorePhase.reading:
        return Broken.document_download;
      case RestorePhase.parsing:
        return Broken.folder_open;
      case RestorePhase.applying:
        return Broken.refresh_circle;
      case RestorePhase.extensions:
        return Broken.cloud_connection;
      case RestorePhase.migrating:
        return Icons.auto_fix_high_rounded;
      case RestorePhase.finished:
        return Broken.tick_circle;
      case RestorePhase.failed:
        return Broken.danger;
      case RestorePhase.idle:
        return Broken.clock;
    }
  }

  String _phaseLabel(AppLocalizations l10n, RestorePhase phase) {
    switch (phase) {
      case RestorePhase.reading:
        return l10n.restore_phase_reading;
      case RestorePhase.parsing:
        return l10n.restore_phase_parsing;
      case RestorePhase.applying:
        return l10n.restore_phase_applying;
      case RestorePhase.extensions:
        return l10n.restore_phase_extensions;
      case RestorePhase.migrating:
        return l10n.restore_phase_migrating;
      case RestorePhase.finished:
        return l10n.restore_screen_done;
      case RestorePhase.failed:
        return l10n.restore_screen_failed;
      case RestorePhase.idle:
        return l10n.restore_screen_title;
    }
  }

  Future<void> _install(
    AppLocalizations l10n,
    List<RestoreMissingExtension> installable,
  ) async {
    setState(() => _installing = true);
    final installed = await ref
        .read(restoreJobProvider)
        .installMissing(installable);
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

  Future<void> _copyUnavailable(
    AppLocalizations l10n,
    List<RestoreMissingExtension> unavailable,
  ) async {
    await Clipboard.setData(
      ClipboardData(
        text: unavailable.map((extension) => extension.label).join('\n'),
      ),
    );
    if (!mounted) return;
    showCenteredToast(
      context,
      l10n.restore_missing_copied,
      icon: Icons.copy_rounded,
    );
  }
}

/// Soft, blurred gradient behind the glass panel.
class _RestoreBackdrop extends StatelessWidget {
  const _RestoreBackdrop({required this.cs, required this.isDark});

  final ColorScheme cs;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              cs.primary.withValues(alpha: isDark ? 0.24 : 0.18),
              cs.surface,
            ),
            cs.surface,
            Color.alphaBlend(
              cs.tertiary.withValues(alpha: isDark ? 0.20 : 0.14),
              cs.surface,
            ),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -90,
            left: -70,
            child: _Glow(color: cs.primary.withValues(alpha: 0.48), size: 280),
          ),
          Positioned(
            bottom: -110,
            right: -70,
            child: _Glow(color: cs.tertiary.withValues(alpha: 0.40), size: 320),
          ),
          Positioned(
            top: 150,
            right: -50,
            child: _Glow(color: cs.secondary.withValues(alpha: 0.30), size: 190),
          ),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}
