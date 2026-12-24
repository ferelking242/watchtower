import 'package:flutter/material.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';

/// Compact settings strip for the empty margin on the other side of the TV
/// reader. It mirrors the controls that used to require the bottom bar or the
/// full settings card: page layout, text size and settings.
class ReaderTvQuickRail extends StatelessWidget {
  static double widthFor(double scale) => 58 * scale;

  static double buttonSizeFor(double scale) => 40 * scale;

  final bool visible;
  final double scale;
  final TvReaderMode mode;
  final double textScale;

  final ValueChanged<TvReaderMode> onMode;
  final VoidCallback onTextScaleDown;
  final VoidCallback onTextScaleUp;
  final VoidCallback onSettings;
  final VoidCallback onHide;
  final VoidCallback? onInteraction;

  const ReaderTvQuickRail({
    super.key,
    required this.visible,
    required this.scale,
    required this.mode,
    required this.textScale,
    required this.onMode,
    required this.onTextScaleDown,
    required this.onTextScaleUp,
    required this.onSettings,
    required this.onHide,
    this.onInteraction,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final size = buttonSizeFor(scale);

    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 160),
      child: ExcludeFocus(
        excluding: !visible,
        child: IgnorePointer(
          ignoring: !visible,
          child: Container(
            width: widthFor(scale),
            decoration: BoxDecoration(
              color: cs.surface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(18 * scale),
              border: Border.all(color: cs.outlineVariant),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              left: false,
              right: false,
              child: NotificationListener<ScrollNotification>(
                onNotification: (_) => true,
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: 9 * scale,
                    vertical: 10 * scale,
                  ),
                  child: FocusTraversalGroup(
                    policy: ReadingOrderTraversalPolicy(),
                    child: Column(
                      children: [
                        _QuickButton(
                          icon: Broken.book_1,
                          label: 'Page seule (horizontal)',
                          selected: mode == TvReaderMode.single,
                          size: size,
                          scale: scale,
                          onPressed: () => onMode(TvReaderMode.single),
                          onInteraction: onInteraction,
                        ),
                        SizedBox(height: 6 * scale),
                        _QuickButton(
                          icon: Broken.book,
                          label: 'Double page (horizontal)',
                          selected: mode == TvReaderMode.spread,
                          size: size,
                          scale: scale,
                          onPressed: () => onMode(TvReaderMode.spread),
                          onInteraction: onInteraction,
                        ),
                        SizedBox(height: 6 * scale),
                        _QuickButton(
                          icon: Broken.arrow_swap_horizontal,
                          label: 'Horizontal continu',
                          selected: mode == TvReaderMode.horizontal,
                          size: size,
                          scale: scale,
                          onPressed: () => onMode(TvReaderMode.horizontal),
                          onInteraction: onInteraction,
                        ),
                        SizedBox(height: 6 * scale),
                        _QuickButton(
                          icon: Broken.layer,
                          label: 'Webtoon vertical',
                          selected: mode == TvReaderMode.cinema,
                          size: size,
                          scale: scale,
                          onPressed: () => onMode(TvReaderMode.cinema),
                          onInteraction: onInteraction,
                        ),
                        SizedBox(height: 8 * scale),
                        Divider(
                          height: 1,
                          color: cs.outlineVariant.withValues(alpha: 0.7),
                        ),
                        SizedBox(height: 8 * scale),
                        _QuickButton(
                          icon: Broken.minus_square,
                          label:
                              'Réduire le texte (${(textScale * 100).round()} %)',
                          size: size,
                          scale: scale,
                          onPressed: textScale <= 1.0 ? null : onTextScaleDown,
                          onInteraction: onInteraction,
                        ),
                        SizedBox(height: 6 * scale),
                        _QuickButton(
                          icon: Broken.add_square,
                          label:
                              'Agrandir le texte (${(textScale * 100).round()} %)',
                          size: size,
                          scale: scale,
                          onPressed: textScale >= 1.75 ? null : onTextScaleUp,
                          onInteraction: onInteraction,
                        ),
                        SizedBox(height: 8 * scale),
                        Divider(
                          height: 1,
                          color: cs.outlineVariant.withValues(alpha: 0.7),
                        ),
                        SizedBox(height: 8 * scale),
                        _QuickButton(
                          icon: Broken.setting_2,
                          label: 'Réglages du lecteur',
                          size: size,
                          scale: scale,
                          onPressed: onSettings,
                          onInteraction: onInteraction,
                        ),
                        SizedBox(height: 6 * scale),
                        _QuickButton(
                          icon: Broken.arrow_down_2,
                          label: 'Masquer les commandes',
                          size: size,
                          scale: scale,
                          onPressed: onHide,
                          onInteraction: onInteraction,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final double size;
  final double scale;
  final VoidCallback? onPressed;
  final VoidCallback? onInteraction;

  const _QuickButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.scale,
    required this.onPressed,
    this.selected = false,
    this.onInteraction,
  });

  @override
  State<_QuickButton> createState() => _QuickButtonState();
}

class _QuickButtonState extends State<_QuickButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.onPressed != null;
    final background = _focused
        ? colors.primary
        : widget.selected
        ? colors.primary.withValues(alpha: 0.20)
        : colors.surfaceContainerHighest.withValues(alpha: 0.55);
    final foreground = _focused
        ? colors.onPrimary
        : !enabled
        ? colors.onSurface.withValues(alpha: 0.32)
        : widget.selected
        ? colors.primary
        : colors.onSurface;

    return FocusableActionDetector(
      onFocusChange: (value) {
        if (value) {
          widget.onInteraction?.call();
          Scrollable.ensureVisible(
            context,
            alignment: 0.5,
            duration: const Duration(milliseconds: 140),
          );
        }
      },
      onShowFocusHighlight: (value) {
        if (mounted && value != _focused) setState(() => _focused = value);
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onInteraction?.call();
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: Tooltip(
        message: widget.label,
        child: Semantics(
          button: true,
          selected: widget.selected,
          enabled: enabled,
          label: widget.label,
          child: Material(
            color: background,
            borderRadius: BorderRadius.circular(11 * widget.scale),
            child: InkWell(
              canRequestFocus: false,
              borderRadius: BorderRadius.circular(11 * widget.scale),
              onTap: widget.onPressed,
              child: SizedBox(
                width: widget.size,
                height: widget.size,
                child: Icon(
                  widget.icon,
                  size: widget.size * 0.50,
                  color: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
