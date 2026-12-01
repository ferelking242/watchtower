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

    return Scaffold(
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
                            if (state.isFinished && state.missing.isNotEmpty) ...[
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

  Widget _actions(AppLocalizations l10n, RestoreProgressState state) {
    if (state.isFinished || state.isFailed) {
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
                onPressed: () =>
                    RestoreNotificationService.instance.restartApp(),
                icon: const Icon(Broken.refresh_circle, size: 18),
                label: Text(l10n.restore_action_restart),
              ),
            ),
          ],
        ],
      );
    }

    if (state.isRunning) {
      return OutlinedButton.icon(
        onPressed: () => context.pop(),
        icon: const Icon(Broken.arrow_left_2, size: 18),
        label: Text(l10n.restore_action_later),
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
