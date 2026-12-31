// ignore_for_file: use_build_context_synchronously

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/tv/tv_focus_guard.dart';
import 'package:watchtower/utils/tv.dart';

// ── Layout constants ──────────────────────────────────────────────────────────
const double _kCaretW = 14.0;
const double _kCaretH = 7.0;
const double _kScreenPad = 10.0;
const double _kGap = 6.0;
const double _kMinMenuH = 80.0;

// ─────────────────────────────────────────────────────────────────────────────
/// Generic reusable adaptive overlay menu — iOS-style floating panel with
/// glassmorphism, directional caret, and smooth Fade+Scale animation.
///
/// Architecture:
/// - [CompositedTransformTarget] wraps the trigger to provide a [LayerLink].
/// - On tap, an [OverlayEntry] is inserted into the nearest [Overlay].
/// - The panel is positioned using the trigger's [RenderBox] coordinates.
/// - [BackdropFilter] provides the glassmorphism effect.
/// - Auto-flips above/below the trigger based on available screen space.
/// - Closes on outside tap or when the returned [close] callback is invoked.
///
/// Example:
/// ```dart
/// AdaptiveOverlayMenuButton(
///   trigger: Padding(
///     padding: EdgeInsets.all(8),
///     child: Icon(Broken.filter, size: 20),
///   ),
///   contentBuilder: (close) => _MyFilterPanel(onClose: close),
/// )
/// ```
// ─────────────────────────────────────────────────────────────────────────────
class AdaptiveOverlayMenuButton extends StatefulWidget {
  /// The tappable widget that anchors the overlay (icon, button, text, …).
  final Widget trigger;

  /// Builds the content shown inside the floating panel.
  /// The [close] callback dismisses the overlay with the exit animation.
  final Widget Function(VoidCallback close) contentBuilder;

  /// Width of the floating panel. Default 220.
  final double menuWidth;

  /// When false the trigger is inert and no panel is opened.
  final bool enabled;

  /// Optional tap action. When set, tapping the trigger calls it instead of
  /// opening the panel.
  final VoidCallback? onTap;

  /// Opens the panel on a long press instead of a tap. Used by chips whose
  /// tap already performs the primary action.
  final bool openMenuOnLongPress;

  const AdaptiveOverlayMenuButton({
    super.key,
    required this.trigger,
    required this.contentBuilder,
    this.menuWidth = 220,
    this.enabled = true,
    this.onTap,
    this.openMenuOnLongPress = false,
  });

  @override
  State<AdaptiveOverlayMenuButton> createState() =>
      _AdaptiveOverlayMenuButtonState();
}

class _AdaptiveOverlayMenuButtonState
    extends State<AdaptiveOverlayMenuButton>
    with SingleTickerProviderStateMixin {
  final _layerLink = LayerLink();
  final _anchorKey = GlobalKey();
  final _scope = FocusScopeNode(debugLabel: 'overlay-menu');
  final _focusNode = FocusNode(debugLabel: 'overlay-menu-trigger');
  OverlayEntry? _entry;
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
  }

  @override
  void dispose() {
    _closeImmediate();
    _scope.dispose();
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  // ── Public helpers ─────────────────────────────────────────────────────────

  void _toggle() {
    if (!widget.enabled) return;
    if (_entry != null) {
      _close();
    } else {
      _open();
    }
  }

  void _open() {
    final renderBox =
        _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    final anchorSize = renderBox.size;
    final anchorPos = renderBox.localToGlobal(Offset.zero);
    // A phone panel is ~250 pt wide; read from ten feet that is a stamp. The
    // panel keeps its design, only its footprint grows.
    final tv = isTvUi(context);
    final menuWidth = tv
        ? (widget.menuWidth * 1.3).clamp(320.0, 460.0).toDouble()
        : widget.menuWidth;

    _entry = OverlayEntry(
      builder: (_) => _OverlayPanel(
        anchorPos: anchorPos,
        anchorSize: anchorSize,
        menuWidth: menuWidth,
        tv: tv,
        focusScope: _scope,
        animation: _ctrl,
        onClose: _close,
        contentBuilder: widget.contentBuilder,
      ),
    );

    Overlay.of(context).insert(_entry!);
    _ctrl.forward(from: 0.0);
    // The panel lives in the Navigator overlay, outside the route that owns the
    // trigger: without this the remote keeps walking the page underneath while
    // the menu is open.
    if (tv) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _entry == null) return;
        TvFocusMover.focusFirstWithin(_scope);
      });
    }
  }

  void _close() {
    _ctrl.reverse().then((_) => _closeImmediate());
  }

  void _closeImmediate() {
    _entry?.remove();
    _entry = null;
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  void _activate() {
    if (!widget.enabled) return;
    _focusNode.requestFocus();
    if (widget.openMenuOnLongPress) {
      // Long press opens the panel; a plain tap / D-pad OK does the same when
      // the trigger has no other primary action, otherwise a television could
      // never reach the category list.
      final onTap = widget.onTap;
      if (onTap != null) {
        onTap();
      } else {
        _toggle();
      }
    } else if (widget.onTap != null) {
      widget.onTap!();
    } else {
      _toggle();
    }
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: KeyedSubtree(
        key: _anchorKey,
        child: Semantics(
          button: widget.enabled,
          child: FocusableActionDetector(
            focusNode: _focusNode,
            enabled: widget.enabled,
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  _activate();
                  return null;
                },
              ),
            },
            // The accent ring is painted once, by TvFocusRing. This trigger used
            // to be a bare GestureDetector, so the D-pad skipped it and the
            // filter / three-dot icons were unreachable.
            child: GestureDetector(
              onTap: _activate,
              onLongPress: widget.openMenuOnLongPress ? _toggle : null,
              behavior: HitTestBehavior.opaque,
              child: widget.trigger,
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
/// The floating panel rendered inside the [Overlay].
/// Handles positioning, backdrop blur, caret, and animation.
// ─────────────────────────────────────────────────────────────────────────────
class _OverlayPanel extends StatelessWidget {
  const _OverlayPanel({
    required this.anchorPos,
    required this.anchorSize,
    required this.menuWidth,
    required this.tv,
    required this.focusScope,
    required this.animation,
    required this.onClose,
    required this.contentBuilder,
  });

  final Offset anchorPos;
  final Size anchorSize;
  final double menuWidth;

  /// Television layout: the panel owns the focus and the back key closes it.
  final bool tv;
  final FocusScopeNode focusScope;
  final AnimationController animation;
  final VoidCallback onClose;
  final Widget Function(VoidCallback close) contentBuilder;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;

    // Glass panel background color
    final bg = isDark
        ? cs.surface.withValues(alpha: 0.80)
        : cs.surfaceContainerHigh.withValues(alpha: 0.92);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : Colors.black.withValues(alpha: 0.06);
    // The caret shares the panel fill, which is translucent and therefore
    // nearly invisible against the page behind it (it has neither the panel's
    // shadow nor its border). Painting the two slanted edges keeps the tip
    // readable on any background, including the solid app bar of Browse.
    final caretEdge = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.black.withValues(alpha: 0.10);

    // ── Vertical placement ─────────────────────────────────────────────────
    final bottomOfAnchor = anchorPos.dy + anchorSize.height;
    final spaceBelow =
        (mq.size.height - bottomOfAnchor - _kGap - _kScreenPad).clamp(
            0.0, double.infinity);
    final spaceAbove =
        (anchorPos.dy - _kGap - _kScreenPad).clamp(0.0, double.infinity);
    final showAbove = spaceBelow < _kMinMenuH && spaceAbove > spaceBelow;

    final double maxMenuH = (showAbove ? spaceAbove : spaceBelow).clamp(
        _kMinMenuH, mq.size.height * 0.65);

    // ── Horizontal placement ───────────────────────────────────────────────
    // Right-align with trigger's right edge, then clamp to screen width.
    final rawLeft = anchorPos.dx + anchorSize.width - menuWidth;
    final left =
        rawLeft.clamp(_kScreenPad, mq.size.width - menuWidth - _kScreenPad);

    // ── Caret alignment (points at trigger center) ─────────────────────────
    final anchorCenterX = anchorPos.dx + anchorSize.width / 2.0;
    final caretFrac =
        ((anchorCenterX - left) / menuWidth).clamp(0.07, 0.93);
    final caretAlignX = caretFrac * 2.0 - 1.0;

    // ── Vertical position ─────────────────────────────────────────────────
    // When the panel opens above the trigger it is anchored by its *bottom*
    // edge, not by `top`. Sizing the offset with `maxMenuH` (the maximum the
    // panel is allowed to grow to) placed a short menu — the seven reading
    // modes, a two-row download menu — far from its button: the panel was
    // reserved a 65 %-of-screen slot and then only filled a fraction of it, so
    // it floated in the middle of the screen. `Positioned(bottom:)` pins the
    // caret to the trigger whatever the real content height turns out to be.
    final double top = bottomOfAnchor + _kGap;
    final double? bottom = showAbove
        ? mq.size.height - anchorPos.dy + _kGap
        : null;

    // ── Animations ────────────────────────────────────────────────────────
    final fadeAnim = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final scaleAnim = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
    );

    // ── Glass panel ────────────────────────────────────────────────────────
    Widget glassPanel = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top caret (panel opens below anchor)
        if (!showAbove)
          Align(
            alignment: Alignment(caretAlignX, 0),
            child: CustomPaint(
              size: const Size(_kCaretW, _kCaretH),
              painter: _CaretPainter(
                color: bg,
                edgeColor: caretEdge,
                pointDown: false,
              ),
            ),
          ),

        // Main panel
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            // The panel is inserted straight into the Navigator overlay, which
            // has no Material ancestor of its own; without this the InkWell
            // rows inside would assert on first build.
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                constraints: BoxConstraints(maxHeight: maxMenuH),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor, width: 0.8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                          alpha: isDark ? 0.42 : 0.13),
                      blurRadius: 30,
                      offset: const Offset(0, 10),
                      spreadRadius: -4,
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: tv
                      ? FocusScope(
                          node: focusScope,
                          child: _TvMenuBackHandler(
                            onClose: onClose,
                            child: contentBuilder(onClose),
                          ),
                        )
                      : contentBuilder(onClose),
                ),
              ),
            ),
          ),
        ),

        // Bottom caret (panel opens above anchor)
        if (showAbove)
          Align(
            alignment: Alignment(caretAlignX, 0),
            child: CustomPaint(
              size: const Size(_kCaretW, _kCaretH),
              painter: _CaretPainter(
                color: bg,
                edgeColor: caretEdge,
                pointDown: true,
              ),
            ),
          ),
      ],
    );

    return AnimatedBuilder(
      animation: animation,
      builder: (_, _) => Stack(
        children: [
          // ── Barrier: close on tap outside ──────────────────────────────
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onClose,
            ),
          ),

          // ── Floating panel ─────────────────────────────────────────────
          Positioned(
            top: bottom == null ? top : null,
            bottom: bottom,
            left: left,
            width: menuWidth,
            child: FadeTransition(
              opacity: fadeAnim,
              child: ScaleTransition(
                scale: scaleAnim,
                alignment: showAbove
                    ? const Alignment(0, 1.0)
                    : const Alignment(0, -1.0),
                child: glassPanel,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Pre-built convenience widgets for use inside the overlay content
// ─────────────────────────────────────────────────────────────────────────────

/// A row item inside an [AdaptiveOverlayMenuButton] panel.
class AdaptiveOverlayItem extends StatelessWidget {
  const AdaptiveOverlayItem({
    super.key,
    this.icon,
    required this.label,
    this.subtitle,
    this.trailing,
    this.selected = false,
    this.enabled = true,
    this.onTap,
  });

  final IconData? icon;
  final String label;
  final String? subtitle;
  final Widget? trailing;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final base = isDark ? Colors.white : Colors.black87;
    final textColor = enabled ? base : base.withValues(alpha: 0.35);

    return InkWell(
      onTap: enabled
          ? () {
              HapticFeedback.selectionClick();
              onTap?.call();
            }
          : null,
      child: Container(
        color: selected ? cs.primary.withValues(alpha: 0.10) : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 18,
                color: selected ? cs.primary : textColor.withValues(alpha: 0.55),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: selected ? cs.primary : textColor,
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textColor.withValues(alpha: 0.55),
                          fontSize: 11,
                          height: 1.25,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
            if (selected && trailing == null)
              Icon(Broken.tick_circle, size: 16, color: cs.primary),
          ],
        ),
      ),
    );
  }
}

/// Section header label inside an [AdaptiveOverlayMenuButton] panel.
class AdaptiveOverlaySection extends StatelessWidget {
  const AdaptiveOverlaySection({super.key, required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: cs.onSurface.withValues(alpha: 0.40),
        ),
      ),
    );
  }
}

/// Thin divider between sections in an [AdaptiveOverlayMenuButton] panel.
class AdaptiveOverlayDivider extends StatelessWidget {
  const AdaptiveOverlayDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Divider(
      height: 1,
      color: isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.06),
    );
  }
}

/// Three-dots (or any anchor) menu rendered inside the shared glass panel.
///
/// Drop-in replacement for [ArrowPopupMenuButton] on screens that must use the
/// same component as the Library filter overlay: same panel, same caret, same
/// entrance animation. The [itemBuilder] API is kept so existing
/// `PopupMenuItem`/`PopupMenuDivider` lists render unchanged.
class AdaptiveOverlayMenu<T> extends StatelessWidget {
  const AdaptiveOverlayMenu({
    super.key,
    required this.itemBuilder,
    this.onSelected,
    this.onCanceled,
    this.initialValue,
    this.tooltip,
    this.icon,
    this.iconSize,
    this.iconColor,
    this.padding = const EdgeInsets.all(8),
    this.child,
    this.enabled = true,
    this.menuWidth = 240,
  });

  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T>? onSelected;
  final VoidCallback? onCanceled;
  final T? initialValue;
  final String? tooltip;
  final Widget? icon;
  final double? iconSize;
  final Color? iconColor;
  final EdgeInsetsGeometry padding;
  final Widget? child;
  final bool enabled;
  final double menuWidth;

  @override
  Widget build(BuildContext context) {
    final trigger = Padding(
      padding: padding,
      child:
          icon ?? child ?? Icon(Icons.more_vert, size: iconSize, color: iconColor),
    );

    return AdaptiveOverlayMenuButton(
      enabled: enabled,
      menuWidth: menuWidth,
      trigger: tooltip != null && tooltip!.isNotEmpty
          ? Tooltip(message: tooltip!, child: trigger)
          : trigger,
      contentBuilder: (close) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in itemBuilder(context)) _buildEntry(context, entry, close),
        ],
      ),
    );
  }

  Widget _buildEntry(
    BuildContext context,
    PopupMenuEntry<T> entry,
    VoidCallback close,
  ) {
    if (entry is PopupMenuDivider) return const AdaptiveOverlayDivider();
    if (entry is! PopupMenuItem<T>) {
      // Other PopupMenuEntry subclasses (e.g. CheckedPopupMenuItem) are rare
      // here; render them inert inside the same row chrome.
      return AdaptiveOverlayItem(
        label: '',
        enabled: false,
        trailing: entry,
      );
    }

    final theme = Theme.of(context);
    final enabled = entry.enabled;
    final textColor = theme.colorScheme.onSurface;
    return InkWell(
      onTap: enabled
          ? () {
              HapticFeedback.selectionClick();
              close();
              if (entry.value == null) {
                onCanceled?.call();
              } else {
                onSelected?.call(entry.value as T);
              }
            }
          : null,
      child: Container(
        color: initialValue != null && entry.value == initialValue
            ? theme.colorScheme.primary.withValues(alpha: 0.10)
            : null,
        padding: (entry.padding as EdgeInsetsGeometry?) ??
            const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        alignment: Alignment.centerLeft,
        child: Opacity(
          opacity: enabled ? 1 : 0.35,
          child: DefaultTextStyle(
            style: (theme.textTheme.bodyMedium ?? const TextStyle())
                .copyWith(color: textColor),
            child: IconTheme(
              data: IconThemeData(color: textColor.withValues(alpha: 0.7)),
              child: entry.child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Caret painter ─────────────────────────────────────────────────────────────
class _CaretPainter extends CustomPainter {
  const _CaretPainter({
    required this.color,
    required this.edgeColor,
    this.pointDown = false,
  });
  final Color color;
  final Color edgeColor;
  final bool pointDown;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    final edge = Paint()
      ..color = edgeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final path = pointDown
        ? (Path()
          ..moveTo(0, 0)
          ..lineTo(size.width, 0)
          ..lineTo(size.width / 2, size.height)
          ..close())
        : (Path()
          ..moveTo(size.width / 2, 0)
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close());
    canvas.drawPath(path, fill);
    // Outline only the two slanted edges: the base sits flush against the
    // panel, so drawing it would show a seam along the rounded corner.
    final tip = pointDown
        ? Offset(size.width / 2, size.height)
        : Offset(size.width / 2, 0);
    final left = pointDown ? Offset.zero : Offset(0, size.height);
    final right =
        pointDown ? Offset(size.width, 0) : Offset(size.width, size.height);
    canvas.drawLine(tip, left, edge);
    canvas.drawLine(tip, right, edge);
  }

  @override
  bool shouldRepaint(_CaretPainter old) =>
      old.color != color ||
      old.edgeColor != edgeColor ||
      old.pointDown != pointDown;
}


/// Closes an overlay panel on the remote's back key.
///
/// The panel is not a route, so the global back handler would pop the page
/// underneath and leave the menu floating over another screen. Escape and the
/// TV back key close the panel itself.
class _TvMenuBackHandler extends StatelessWidget {
  const _TvMenuBackHandler({required this.onClose, required this.child});

  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.escape ||
            key == LogicalKeyboardKey.goBack ||
            key == LogicalKeyboardKey.browserBack) {
          onClose();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}
