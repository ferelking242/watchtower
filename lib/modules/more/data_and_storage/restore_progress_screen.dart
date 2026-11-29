import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';

import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_job.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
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

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                elevation: 10,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(l10n, state),
                      const SizedBox(height: 6),
                      _body(l10n, state),
                      if (state.isFinished && state.missing.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _missingSection(l10n, state),
                      ],
                      if (state.isFinished || state.isFailed) ...[
                        const SizedBox(height: 20),
                        _finishedActions(l10n, state),
                      ] else if (!state.isRunning) ...[
                        const SizedBox(height: 20),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => context.pop(),
                            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(AppLocalizations l10n, RestoreProgressState state) {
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
    return Column(
      children: [
        // Illustration header: the same animation family the empty states use,
        // so the restore reads as part of the app rather than a system dialog.
        SizedBox(
          width: 132,
          height: 132,
          child: Lottie.asset(
            asset,
            repeat: state.isRunning,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  Widget _body(AppLocalizations l10n, RestoreProgressState state) {
    final cs = Theme.of(context).colorScheme;
    final detail = state.error ?? state.detail;
    final fraction = state.fraction;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (detail != null && detail.isNotEmpty)
          Text(
            detail,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        if (state.isRunning) ...[
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            state.total > 0
                ? l10n.restore_progress_count(state.done, state.total)
                : l10n.restore_screen_waiting,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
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

  Widget _finishedActions(AppLocalizations l10n, RestoreProgressState state) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => context.pop(),
            child: Text(l10n.restore_action_later),
          ),
        ),
        if (state.isFinished) ...[
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: () => RestoreNotificationService.instance.restartApp(),
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: Text(l10n.restore_action_restart),
            ),
          ),
        ],
      ],
    );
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
