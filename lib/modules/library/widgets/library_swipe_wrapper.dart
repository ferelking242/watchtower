import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/library/services/library_swipe_actions.dart';
import 'package:watchtower/modules/more/settings/library/providers/library_settings_provider.dart';
import 'package:watchtower/providers/l10n_providers.dart';

/// Wraps a library entry so the configured left/right swipe actions run.
///
/// The card follows the finger with resistance and stays offset while the
/// action runs, then springs back. It never leaves the list, so the entry
/// remains visible after a mark-as-read or a delete confirmation.
class LibrarySwipeWrapper extends ConsumerStatefulWidget {
  const LibrarySwipeWrapper({
    super.key,
    required this.manga,
    required this.child,
    this.borderRadius = 5,
    this.backgroundInsetBottom = 0,
  });

  final Manga manga;
  final Widget child;
  final double borderRadius;

  /// Keeps the action colour behind the cover only; the caption below stays
  /// transparent instead of turning into a long rectangular slab.
  final double backgroundInsetBottom;

  @override
  ConsumerState<LibrarySwipeWrapper> createState() =>
      _LibrarySwipeWrapperState();
}

class _LibrarySwipeWrapperState extends ConsumerState<LibrarySwipeWrapper>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _offset = ValueNotifier<double>(0);
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Animation<double>? _tween;
  double _width = 1;
  bool _busy = false;
  int _left = 2;
  int _right = 2;

  @override
  void initState() {
    super.initState();
    _settle.addListener(() {
      final tween = _tween;
      if (tween != null) _offset.value = tween.value;
    });
  }

  @override
  void dispose() {
    _settle.dispose();
    _offset.dispose();
    super.dispose();
  }

  Future<void> _animateTo(
    double target, {
    Duration duration = const Duration(milliseconds: 220),
    Curve curve = Curves.easeOutCubic,
  }) {
    _settle.stop();
    _tween = Tween<double>(begin: _offset.value, end: target).animate(
      CurvedAnimation(parent: _settle, curve: curve),
    );
    _settle.duration = duration;
    _settle.reset();
    final done = Completer<void>();
    _settle.forward().whenComplete(() {
      if (!done.isCompleted) done.complete();
    });
    return done.future;
  }

  void _onDragStart(DragStartDetails _) {
    if (_busy) return;
    _settle.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_busy) return;
    final left = _left;
    final right = _right;
    var next = _offset.value + details.delta.dx;
    if (next > 0 && right == 2) next = 0;
    if (next < 0 && left == 2) next = 0;

    final threshold = _width * 0.2;
    final resisted = next.abs() <= threshold
        ? next
        : next.sign * (threshold + (next.abs() - threshold) * 0.35);
    final limit = _width * 0.55;
    _offset.value = resisted.clamp(-limit, limit);
  }

  Future<void> _onDragEnd(DragEndDetails details) async {
    if (_busy) return;
    final dx = _offset.value;
    final velocity = details.velocity.pixelsPerSecond.dx;
    final action = dx > 0 ? _right : _left;
    final fastEnough = velocity.abs() > 520 && velocity.sign == dx.sign;
    final farEnough = dx.abs() >= _width * 0.22;

    if (action == 2 || dx == 0 || (!farEnough && !fastEnough)) {
      await _animateTo(0);
      return;
    }

    _busy = true;
    await _animateTo(
      dx.sign * _width * 0.42,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
    );
    if (!mounted) return;

    await runLibrarySwipeAction(
      ref,
      widget.manga,
      action,
      context: context,
    );
    if (!mounted) return;

    _busy = false;
    await _animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutBack,
    );
  }

  void _onDragCancel() {
    if (!_busy) _animateTo(0);
  }

  @override
  Widget build(BuildContext context) {
    _left = ref.watch(librarySwipeLeftProvider);
    _right = ref.watch(librarySwipeRightProvider);
    final left = _left;
    final right = _right;
    if (left == 2 && right == 2) return widget.child;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth.isFinite && constraints.maxWidth > 0) {
          _width = constraints.maxWidth;
        }
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          onHorizontalDragCancel: _onDragCancel,
          child: ValueListenableBuilder<double>(
            valueListenable: _offset,
            builder: (context, dx, _) {
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  _background(dx),
                  Transform.translate(
                    offset: Offset(dx, 0),
                    child: RepaintBoundary(child: widget.child),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _background(double dx) {
    final action = dx >= 0 ? _right : _left;
    if (action == 2) return const SizedBox.shrink();
    final progress = (_offset.value.abs() / (_width * 0.22)).clamp(0.0, 1.0);
    return Positioned.fill(
      child: Padding(
        padding: EdgeInsets.only(bottom: widget.backgroundInsetBottom),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: Opacity(
            opacity: progress,
            child: _SwipeBackground(
              alignment: dx >= 0
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              action: action,
            ),
          ),
        ),
      ),
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({required this.alignment, required this.action});

  final Alignment alignment;
  final int action;

  @override
  Widget build(BuildContext context) {
    final label = action >= 0 && action < kLibrarySwipeActions.length
        ? librarySwipeActionLabel(context.l10n, action)
        : '';
    final icon = switch (action) {
      0 || 1 => Icons.done_all,
      3 => Icons.library_add,
      4 => Icons.download,
      5 => Icons.share,
      6 => Icons.link,
      7 => Icons.library_add_check_outlined,
      8 => Icons.remove_done,
      9 => Icons.delete_outline,
      _ => Icons.check,
    };
    final mirrored = alignment == Alignment.centerRight;
    final destructive = action == 9;
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: destructive
          ? Theme.of(context).colorScheme.errorContainer
          : Theme.of(context).colorScheme.primaryContainer,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: mirrored ? TextDirection.rtl : TextDirection.ltr,
        children: [
          Icon(
            icon,
            size: 18,
            color: destructive
                ? Theme.of(context).colorScheme.onErrorContainer
                : null,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: destructive
                    ? Theme.of(context).colorScheme.onErrorContainer
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
