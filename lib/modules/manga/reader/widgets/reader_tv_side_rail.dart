import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/providers/l10n_providers.dart';

/// Vertical action rail used by the manga reader on Android TV.
///
/// A television leaves large empty gutters on both sides of a portrait manga
/// page. The rail lives in one of those gutters instead of the phone bottom
/// bar, so every control stays reachable with a D-pad and nothing covers the
/// artwork. It is only mounted when [visible] is true; the reader reserves the
/// matching width so the page is never drawn under it.
class ReaderTvActionRail extends StatelessWidget {
  /// Width of the rail for a given chrome [scale].
  static double widthFor(double scale) => 104 * scale;

  /// Size of one square button for a given chrome [scale].
  static double buttonSizeFor(double scale) => 64 * scale;

  final bool visible;
  final double scale;

  /// Focus target used when the reader shows its UI. The settings button is
  /// first so one D-pad press reaches the panel the user asked for.
  final FocusNode? settingsFocusNode;

  final ReaderMode? readerMode;
  final bool doublePage;
  final bool cropBorders;
  final bool locked;
  final bool canZoom;
  final double zoom;
  final bool hasPreviousChapter;
  final bool hasNextChapter;

  final VoidCallback onPreviousChapter;
  final VoidCallback onNextChapter;
  final VoidCallback onReaderModePressed;
  final VoidCallback onDoublePagePressed;
  final VoidCallback onCropPressed;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomReset;
  final VoidCallback onSettingsPressed;
  final VoidCallback onLockPressed;

  const ReaderTvActionRail({
    super.key,
    required this.visible,
    required this.scale,
    this.settingsFocusNode,
    required this.readerMode,
    required this.doublePage,
    required this.cropBorders,
    required this.locked,
    required this.canZoom,
    required this.zoom,
    required this.hasPreviousChapter,
    required this.hasNextChapter,
    required this.onPreviousChapter,
    required this.onNextChapter,
    required this.onReaderModePressed,
    required this.onDoublePagePressed,
    required this.onCropPressed,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onZoomReset,
    required this.onSettingsPressed,
    required this.onLockPressed,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final size = buttonSizeFor(scale);
    final gap = 10 * scale;

    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      child: ExcludeFocus(
        excluding: !visible,
        child: IgnorePointer(
          ignoring: !visible,
          child: Container(
            width: widthFor(scale),
            color: Colors.black.withValues(alpha: 0.62),
            child: SafeArea(
              top: false,
              right: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(vertical: 12 * scale, horizontal: 8 * scale),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TvRailButton(
                      icon: Broken.setting_4,
                      label: l10n.settings,
                      size: size,
                      scale: scale,
                      focusNode: settingsFocusNode,
                      onPressed: onSettingsPressed,
                    ),
                    SizedBox(height: gap),
                    _TvRailButton(
                      icon: Broken.setting_2,
                      label: l10n.reading_mode,
                      size: size,
                      scale: scale,
                      onPressed: onReaderModePressed,
                    ),
                    SizedBox(height: gap),
                    _TvRailButton(
                      icon: doublePage ? Broken.book_1 : Broken.book,
                      label: l10n.double_page,
                      size: size,
                      scale: scale,
                      selected: doublePage,
                      onPressed: onDoublePagePressed,
                    ),
                    SizedBox(height: gap),
                    _TvRailButton(
                      icon: Broken.crop,
                      label: l10n.crop_borders,
                      size: size,
                      scale: scale,
                      selected: cropBorders,
                      onPressed: onCropPressed,
                    ),
                    if (canZoom) ...[
                      SizedBox(height: gap),
                      _TvRailButton(
                        icon: Broken.add,
                        label: l10n.zoom_in,
                        size: size,
                        scale: scale,
                        onPressed: onZoomIn,
                      ),
                      SizedBox(height: gap),
                      _TvRailButton(
                        icon: Broken.minus,
                        label: l10n.zoom_out,
                        size: size,
                        scale: scale,
                        onPressed: onZoomOut,
                      ),
                      SizedBox(height: gap),
                      _TvRailButton(
                        icon: Broken.refresh_2,
                        label: l10n.zoom_reset,
                        size: size,
                        scale: scale,
                        selected: zoom > 1.01,
                        onPressed: onZoomReset,
                      ),
                    ],
                    SizedBox(height: gap * 1.5),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                    SizedBox(height: gap),
                    _TvRailButton(
                      icon: Broken.previous,
                      label: l10n.media_previous_chapter,
                      size: size,
                      scale: scale,
                      onPressed: hasPreviousChapter ? onPreviousChapter : null,
                    ),
                    SizedBox(height: gap),
                    _TvRailButton(
                      icon: Broken.next,
                      label: l10n.next_chapter,
                      size: size,
                      scale: scale,
                      onPressed: hasNextChapter ? onNextChapter : null,
                    ),
                    SizedBox(height: gap),
                    _TvRailButton(
                      icon: locked ? Broken.lock : Broken.lock_circle,
                      label: locked
                          ? l10n.reader_unlock_screen
                          : l10n.reader_lock_screen,
                      size: size,
                      scale: scale,
                      selected: locked,
                      onPressed: onLockPressed,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Right-hand rail: current page, chapter progress and the reading mode name.
///
/// Kept non-interactive on purpose. Page turns stay on the D-pad arrows (and
/// the chapter buttons on the action rail), so the page never loses its
/// full-width tap zones to a slider that is awkward to drive with a remote.
class ReaderTvPageRail extends StatelessWidget {
  static double widthFor(double scale) => 104 * scale;

  final bool visible;
  final double scale;
  final String pageLabel;
  final int totalPages;
  final double progress;
  final String modeLabel;

  const ReaderTvPageRail({
    super.key,
    required this.visible,
    required this.scale,
    required this.pageLabel,
    required this.totalPages,
    required this.progress,
    required this.modeLabel,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      child: IgnorePointer(
        ignoring: true,
        child: Container(
          width: widthFor(scale),
          color: Colors.black.withValues(alpha: 0.62),
          child: SafeArea(
            top: false,
            left: false,
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: 20 * scale,
                horizontal: 12 * scale,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    pageLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 4 * scale),
                  Text(
                    '/ $totalPages',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 15,
                    ),
                  ),
                  SizedBox(height: 20 * scale),
                  Expanded(
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                          minHeight: 8 * scale,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 20 * scale),
                  Text(
                    modeLabel,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TvRailButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final double size;
  final double scale;
  final FocusNode? focusNode;
  final VoidCallback? onPressed;
  final bool selected;

  const _TvRailButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.scale,
    this.focusNode,
    this.onPressed,
    this.selected = false,
  });

  @override
  State<_TvRailButton> createState() => _TvRailButtonState();
}

class _TvRailButtonState extends State<_TvRailButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.onPressed != null;
    final background = _focused
        ? colors.primary
        : widget.selected
        ? colors.primary.withValues(alpha: 0.30)
        : Colors.white.withValues(alpha: 0.10);
    final foreground = _focused
        ? colors.onPrimary
        : enabled
        ? Colors.white
        : Colors.white38;

    return FocusableActionDetector(
      focusNode: widget.focusNode,
      onFocusChange: (value) {
        if (value) {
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
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: widget.selected,
        label: widget.label,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(14 * widget.scale),
          child: InkWell(
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(14 * widget.scale),
            onTap: widget.onPressed,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.icon,
                    size: widget.size * 0.40,
                    color: foreground,
                  ),
                  SizedBox(height: 3 * widget.scale),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4 * widget.scale),
                    child: Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
